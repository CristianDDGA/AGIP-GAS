import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/venta.dart';
import '../../services/ventas_service.dart';
import '../../utils/admin_tema.dart';
import '../../utils/visor_pdf.dart';

/// Pregunta de sí o no antes de una acción que sale del panel (subir a Drive, anular una venta).
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  required String aceptar,
}) async {
  final respuesta = await showDialog<bool>(
    context: context,
    builder: (contexto) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(contexto, true), child: Text(aceptar)),
      ],
    ),
  );
  return respuesta == true;
}

/// Vista previa de un PDF en un modal, con botón para descargarlo.
Future<void> mostrarVistaPrevia(
  BuildContext context, {
  required String titulo,
  required Uint8List bytes,
  required VoidCallback descargar,
}) {
  return showDialog<void>(
    context: context,
    builder: (contexto) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: 960,
        height: 640,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(child: Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  OutlinedButton.icon(
                    onPressed: descargar,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Descargar PDF'),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(contexto),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: Padding(padding: const EdgeInsets.all(12), child: visorPdf(bytes))),
          ],
        ),
      ),
    ),
  );
}

/// Una hoja de venta con el formato oficial, en un modal (como "Ver" del prototipo).
/// Si se pasa [onAnular], cada venta vigente tiene un botón para anularla.
Future<void> mostrarHoja(
  BuildContext context, {
  required String fecha,
  required String vendedor,
  required int hoja,
  required List<Venta> ventas,
  Future<void> Function(Venta venta)? onAnular,
}) {
  // Una fila es una línea: las compras de la misma cédula se suman en ella. Una anulada solo se muestra si
  // ninguna línea vigente quedó en su fila (al anular, las filas siguientes suben y pueden ocupar su lugar).
  final lineaEn = {for (final l in agruparLineas(ventas)) l.fila: l};
  final anuladaEn = {for (final v in ventas.where((v) => v.anulada)) v.fila: v};
  final vigentes = ventas.where((v) => !v.anulada);
  final total = vigentes.fold<int>(0, (s, v) => s + v.totalCentavos);
  const celda = TextStyle(fontSize: 12);
  const cab = TextStyle(fontSize: 12, fontWeight: FontWeight.bold);

  Widget c(String t, {TextStyle? estilo}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(t, style: estilo ?? celda, textAlign: TextAlign.center),
      );

  Widget boton(Venta v, BuildContext contexto, {required bool variasCompras}) {
    final etiqueta = variasCompras ? 'Anular ${v.cantidad} · ${v.formaPago}' : 'Anular';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: AdminTema.error,
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        onPressed: () async {
          final ok = await confirmar(
            contexto,
            titulo: 'Anular venta',
            mensaje: variasCompras
                ? 'Se anulará la compra de ${v.cantidad} tanque(s) en ${v.formaPago} de la cédula ${v.cedula} '
                    '(fila ${v.fila}). Las demás compras de esa cédula siguen en la hoja. '
                    'Esta acción no se puede deshacer desde el panel.'
                : 'La fila ${v.fila} (cédula ${v.cedula}) quedará marcada como ANULADA en la hoja. '
                    'Esta acción no se puede deshacer desde el panel.',
            aceptar: 'Anular',
          );
          if (!ok || !contexto.mounted) return;
          await onAnular!(v);
          if (contexto.mounted) Navigator.pop(contexto);
        },
        child: Text(etiqueta, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget botones(LineaHoja? linea, BuildContext contexto) {
    if (linea == null || onAnular == null) return c('');
    final varias = linea.ventas.length > 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (final v in linea.ventas) boton(v, contexto, variasCompras: varias)],
    );
  }

  return showDialog<void>(
    context: context,
    builder: (contexto) {
      final filas = <TableRow>[
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFF4F4F5)),
          children: [
            c('Nro.', estilo: cab),
            c('Nombres y apellidos', estilo: cab),
            c('Nro. cédula', estilo: cab),
            c('Dirección', estilo: cab),
            c('Cantidad', estilo: cab),
            c('Precio unit.', estilo: cab),
            c('Precio total', estilo: cab),
            c('Firma', estilo: cab),
            c('', estilo: cab),
          ],
        ),
        for (var i = 1; i <= 20; i++)
          if (!lineaEn.containsKey(i) && anuladaEn.containsKey(i))
            TableRow(children: [
              c('$i'),
              c('ANULADA', estilo: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AdminTema.error)),
              c(''),
              c(''),
              c(''),
              c(''),
              c(''),
              c(''),
              c(''),
            ])
          else
            TableRow(children: [
              c('$i'),
              c(''),
              c(lineaEn[i]?.cedula ?? ''),
              c(''),
              c(lineaEn[i] == null ? '' : '${lineaEn[i]!.cantidad}'),
              c(lineaEn[i] == null ? '' : dolares(lineaEn[i]!.unitarioCentavos)),
              c(lineaEn[i] == null ? '' : dolares(lineaEn[i]!.totalCentavos)),
              c(''),
              botones(lineaEn[i], contexto),
            ]),
        TableRow(children: [
          c(''),
          c(''),
          c(''),
          c(''),
          c(''),
          c('TOTAL:', estilo: cab),
          c(dolares(total), estilo: cab),
          c(''),
          c(''),
        ]),
      ];

      return Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 760),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Hoja $hoja · ${fechaCorta(fecha)}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.pop(contexto),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black)),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Distribuidor de GLP "Comercial Dieguito"', textAlign: TextAlign.center, style: cab),
                      const Text('VEPAGAS', textAlign: TextAlign.center, style: cab),
                      const Text('Venta diaria de cilindros GLP', textAlign: TextAlign.center, style: celda),
                      const SizedBox(height: 6),
                      Text('Lugar y fecha: Bodega Central, ${fechaCorta(fecha)}   ·   Hoja $hoja   ·   $vendedor',
                          style: celda),
                      const SizedBox(height: 8),
                      Table(border: TableBorder.all(color: Colors.black), children: filas),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// La foto de un comprobante de transferencia, ampliable, en un modal.
Future<void> mostrarFoto(BuildContext context, Uint8List bytes) {
  return showDialog<void>(
    context: context,
    builder: (contexto) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Comprobante de transferencia',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(contexto),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: InteractiveViewer(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
