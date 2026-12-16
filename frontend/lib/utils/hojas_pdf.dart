import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/venta.dart';

/// Hoja de registro oficial armada en el teléfono, para imprimir sin internet.
///
/// Usa la misma plantilla y las mismas coordenadas que el servidor (backend/utils/hoja_pdf.py):
/// página horizontal de 792 x 612 puntos, con las columnas y filas medidas sobre la plantilla.
/// Como en el servidor, las anuladas no van en la hoja y las filas válidas se numeran 1, 2, 3…
const double _ancho = 792;
const double _alto = 612;
const int _filas = 20;

/// Borde superior de cada fila (desde arriba) y fondo de la última fila.
const List<double> _topes = [
  123.8, 145.6, 167.3, 189.0, 210.7, 232.4, 254.2, 275.9, 297.6, 319.3,
  341.0, 362.8, 384.5, 406.2, 427.9, 449.6, 471.4, 493.1, 514.8, 536.5,
];
const double _fondoUltimaFila = 557.3;
const double _yTotal = 565.0;

/// Columnas de la plantilla (x inicial y final).
const _colCedula = (290.0, 374.0);
const _colCantidad = (459.0, 520.0);
const _colUnit = (520.0, 581.0);
const _colTotal = (581.0, 641.0);

/// Genera un PDF con una página por hoja (o la plantilla vacía si no hay ventas).
Future<Uint8List> generarHojasPdf(List<Venta> ventas) async {
  final plantilla = (await rootBundle.load('assets/plantilla_hoja.pdf')).buffer.asUint8List();
  final imagen = await Printing.raster(plantilla, pages: [0], dpi: 150).first;
  final fondo = pw.MemoryImage(await imagen.toPng());
  final formato = PdfPageFormat(_ancho, _alto, marginAll: 0);

  final documento = pw.Document();
  final hojas = _agrupar(ventas);
  if (hojas.isEmpty) {
    documento.addPage(_pagina(fondo, formato, null));
  }
  for (final hoja in hojas) {
    documento.addPage(_pagina(fondo, formato, hoja));
  }
  return documento.save();
}

/// Una hoja: su fecha, su número y sus ventas vigentes, ya ordenadas por fila.
class _Hoja {
  _Hoja(this.fecha, this.filas);

  final String fecha;
  final List<Venta> filas;
}

List<_Hoja> _agrupar(List<Venta> ventas) {
  final grupos = <(String, int), List<Venta>>{};
  for (final venta in ventas) {
    if (venta.anulada) continue;
    grupos.putIfAbsent((venta.fechaVenta, venta.hoja), () => []).add(venta);
  }
  final claves = grupos.keys.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [
    for (final clave in claves)
      _Hoja(clave.$1, grupos[clave]!..sort((a, b) => a.fila.compareTo(b.fila))),
  ];
}

pw.Page _pagina(pw.ImageProvider fondo, PdfPageFormat formato, _Hoja? hoja) {
  final cuadros = <pw.Widget>[
    pw.Positioned.fill(child: pw.Image(fondo, fit: pw.BoxFit.fill)),
  ];
  var cantidadTotal = 0;
  var importeTotal = 0;

  if (hoja != null) {
    cuadros.add(_texto(118, 150, 77, _fechaDdMmAaaa(hoja.fecha)));
    for (final venta in hoja.filas) {
      if (venta.fila < 1 || venta.fila > _filas) continue;
      final y = _centroFila(venta.fila);
      final unitario = venta.cantidad == 0 ? 0 : venta.totalCentavos ~/ venta.cantidad;
      cuadros.add(_celda(_colCedula, y, venta.cedula));
      cuadros.add(_celda(_colCantidad, y, '${venta.cantidad}'));
      cuadros.add(_celda(_colUnit, y, _dinero(unitario)));
      cuadros.add(_celda(_colTotal, y, _dinero(venta.totalCentavos)));
      cantidadTotal += venta.cantidad;
      importeTotal += venta.totalCentavos;
    }
    cuadros.add(_celda((459.0, 480.0), _yTotal, '$cantidadTotal', negrita: true));
    cuadros.add(_celda(_colTotal, _yTotal, _dinero(importeTotal), negrita: true));
  }

  return pw.Page(
    pageFormat: formato,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.SizedBox(width: _ancho, height: _alto, child: pw.Stack(children: cuadros)),
  );
}

/// Centro vertical (desde arriba) de la fila `nro` (1 a 20), en el mismo lugar que en el servidor.
double _centroFila(int nro) {
  final arriba = _topes[nro - 1];
  final abajo = nro < _filas ? _topes[nro] - 1 : _fondoUltimaFila;
  return (arriba + abajo) / 2;
}

/// Texto alineado a la izquierda, a la altura de `y` (centro de la línea).
pw.Widget _texto(double x, double ancho, double y, String texto) => pw.Positioned(
      left: x,
      top: y - 6,
      child: pw.SizedBox(
        width: ancho,
        height: 12,
        child: pw.Text(texto, style: const pw.TextStyle(fontSize: 9)),
      ),
    );

/// Texto centrado en una columna de la plantilla.
pw.Widget _celda((double, double) columna, double y, String texto, {bool negrita = false}) => pw.Positioned(
      left: columna.$1,
      top: y - 6,
      child: pw.SizedBox(
        width: columna.$2 - columna.$1,
        height: 12,
        child: pw.Center(
          child: pw.Text(
            texto,
            style: pw.TextStyle(fontSize: 9, fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal),
          ),
        ),
      ),
    );

String _dinero(int centavos) => (centavos / 100).toStringAsFixed(2);

/// AAAA-MM-DD → dd/mm/aaaa
String _fechaDdMmAaaa(String iso) {
  final p = iso.split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}
