import 'dart:typed_data';

import 'descarga_web.dart' if (dart.library.io) 'descarga_stub.dart' as impl;

/// Descarga un archivo (CSV o PDF). En la web lo guarda el navegador; fuera de la web no aplica.
void descargarArchivo(String nombre, Uint8List bytes, String tipo) => impl.descargarArchivo(nombre, bytes, tipo);
