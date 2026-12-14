import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'visor_pdf_web.dart' if (dart.library.io) 'visor_pdf_stub.dart' as impl;

/// Muestra un PDF dentro de la app. En la web usa el visor del navegador; fuera de la web muestra un aviso.
Widget visorPdf(Uint8List bytes) => impl.visorPdf(bytes);
