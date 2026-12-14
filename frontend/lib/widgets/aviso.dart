import 'package:flutter/material.dart';

import '../utils/admin_tema.dart';

/// Aviso centrado del panel: éxito o error. Reemplaza a los mensajes pequeños de abajo.
/// Tiene una franja amarilla de la marca, un círculo con el icono y un solo botón para cerrarlo.
enum TipoAviso { exito, error }

const _verde = Color(0xFF15803D);

Future<void> mostrarAviso(
  BuildContext context, {
  required TipoAviso tipo,
  required String titulo,
  required String mensaje,
}) {
  final exito = tipo == TipoAviso.exito;
  final color = exito ? _verde : AdminTema.error;
  final icono = exito ? Icons.check_rounded : Icons.close_rounded;

  return showDialog<void>(
    context: context,
    builder: (contexto) => Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(height: 6, color: AdminTema.amarillo),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 4)),
                    child: Icon(icono, color: color, size: 44),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    titulo.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AdminTema.tinta,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    mensaje,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AdminTema.mutado, fontSize: 14, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => Navigator.pop(contexto),
                      child: const Text('ACEPTAR', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Aviso de éxito en el centro de la pantalla.
Future<void> avisarExito(BuildContext context, String titulo, String mensaje) =>
    mostrarAviso(context, tipo: TipoAviso.exito, titulo: titulo, mensaje: mensaje);

/// Aviso de error en el centro de la pantalla (mensaje de la API).
Future<void> avisarError(BuildContext context, String mensaje) =>
    mostrarAviso(context, tipo: TipoAviso.error, titulo: 'No se pudo', mensaje: mensaje);
