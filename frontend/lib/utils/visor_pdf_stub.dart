import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Fuera de la web no hay visor integrado: la vista previa se hace en el navegador.
Widget visorPdf(Uint8List bytes) => const Center(
      child: Text('La vista previa del PDF está disponible en la versión web del panel.'),
    );
