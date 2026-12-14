import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

int _contador = 0;

/// Visor de PDF con un iframe del navegador sobre un Blob con los bytes del archivo.
Widget visorPdf(Uint8List bytes) {
  final partes = <JSAny>[bytes.toJS].toJS;
  final opciones = {'type': 'application/pdf'}.jsify()! as JSObject;
  final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>(partes, opciones);
  final url = (globalContext['URL'] as JSObject).callMethod<JSString>('createObjectURL'.toJS, blob).toDart;
  final tipo = 'visor-pdf-${_contador++}';
  ui_web.platformViewRegistry.registerViewFactory(tipo, (int id) {
    final doc = globalContext['document'] as JSObject;
    final marco = doc.callMethod<JSObject>('createElement'.toJS, 'iframe'.toJS);
    marco['src'] = url.toJS;
    final estilo = marco['style'] as JSObject;
    estilo['width'] = '100%'.toJS;
    estilo['height'] = '100%'.toJS;
    estilo['border'] = '0'.toJS;
    return marco;
  });
  return HtmlElementView(viewType: tipo);
}
