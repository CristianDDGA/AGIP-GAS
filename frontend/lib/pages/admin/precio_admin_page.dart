import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../services/api_exception.dart';
import '../../utils/admin_tema.dart';
import '../../widgets/aviso.dart';

class PrecioAdminPage extends ConsumerStatefulWidget {
  const PrecioAdminPage({super.key});

  @override
  ConsumerState<PrecioAdminPage> createState() => _PrecioAdminPageState();
}

class _PrecioAdminPageState extends ConsumerState<PrecioAdminPage> {
  final _nuevo = TextEditingController();
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _nuevo.dispose();
    super.dispose();
  }

  Future<void> _cambiar() async {
    final valor = double.tryParse(_nuevo.text.trim().replaceAll(',', '.'));
    if (valor == null || valor <= 0 || valor > 10000) {
      setState(() {
        _error = 'Escribe un precio válido, por ejemplo 1.65.';
      });
      return;
    }
    final centavos = (valor * 100).round();
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Cambiar precio'),
        content: Text('El nuevo precio por tanque será ${dolares(centavos)}.\n'
            'Rige para ventas nuevas. Los teléfonos lo reciben cuando se conectan a internet.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('Cambiar')),
        ],
      ),
    );
    if (confirmado != true) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      await ref.read(adminServiceProvider).cambiarPrecio(token, centavos);
      _nuevo.clear();
      ref.invalidate(precioAdminProvider);
      if (mounted) avisarExito(context, 'Precio actualizado', 'El precio vigente ahora es ${dolares(centavos)} por tanque.');
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final precio = ref.watch(precioAdminProvider);
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: AdminTema.tarjeta(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              precio.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(e.toString()),
                data: (centavos) => Text(
                  centavos == null ? 'Todavía no hay precio.' : 'Precio vigente: ${dolares(centavos)} por tanque',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Nuevo precio por tanque (USD)', style: TextStyle(color: AdminTema.mutado, fontSize: 13)),
              const SizedBox(height: 6),
              Row(
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _nuevo,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(hintText: '1.65', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: AdminTema.botonPrincipal(),
                    onPressed: _guardando ? null : _cambiar,
                    child: _guardando
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Cambiar precio'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Rige para ventas nuevas. Cada teléfono lo recibe cuando se conecta a internet; hasta entonces usa el anterior.',
                style: TextStyle(color: AdminTema.mutado, fontSize: 13),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AdminTema.error)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const HistorialPrecios(),
      ],
    );
  }
}

/// Historial de cambios del precio: la fecha de cada cambio, el valor anterior y el nuevo.
class HistorialPrecios extends ConsumerWidget {
  const HistorialPrecios({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historial = ref.watch(historialPrecioProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Historial de cambios', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        historial.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(e.toString(), style: const TextStyle(color: AdminTema.error)),
          data: (lista) => TablaAdmin(
            encabezados: const ['Fecha', 'Antes', 'Nuevo'],
            filas: [
              for (var i = 0; i < lista.length; i++)
                [
                  Text(fechaCorta(lista[i].desde.substring(0, 10))),
                  Text(i + 1 < lista.length ? dolares(lista[i + 1].precioCentavos) : '—'),
                  Text(dolares(lista[i].precioCentavos)),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
