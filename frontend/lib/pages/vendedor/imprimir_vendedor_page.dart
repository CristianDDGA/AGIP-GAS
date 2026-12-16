import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../controllers/ventas_controller.dart';
import '../../utils/hojas_pdf.dart';
import '../../utils/vendedor_tema.dart';
import '../../widgets/aviso.dart';

String _iso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

String _corta(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

/// Imprimir: las hojas de registro de este vendedor, con el formato oficial, para un rango de fechas.
class ImprimirVendedorPage extends ConsumerStatefulWidget {
  const ImprimirVendedorPage({super.key});

  @override
  ConsumerState<ImprimirVendedorPage> createState() => _ImprimirVendedorPageState();
}

class _ImprimirVendedorPageState extends ConsumerState<ImprimirVendedorPage> {
  late DateTime _desde;
  late DateTime _hasta;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _hasta = DateTime(hoy.year, hoy.month, hoy.day);
    _desde = _hasta;
  }

  Future<void> _elegir(bool inicio) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicio ? _desde : _hasta,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida == null) return;
    setState(() {
      if (inicio) {
        _desde = elegida;
        if (_hasta.isBefore(_desde)) _hasta = _desde;
      } else {
        _hasta = elegida;
        if (_desde.isAfter(_hasta)) _desde = _hasta;
      }
    });
  }

  Future<void> _imprimir() async {
    setState(() => _ocupado = true);
    try {
      // El PDF se arma en el teléfono con las ventas guardadas: no necesita internet.
      final ventas = await ref.read(ventasEntreProvider((_iso(_desde), _iso(_hasta))).future);
      final bytes = await generarHojasPdf(ventas);
      if (!mounted) return;
      await Printing.layoutPdf(
        name: 'hojas_${_iso(_desde)}_${_iso(_hasta)}.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (mounted) await avisarError(context, 'No se pudo preparar las hojas. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ventas = ref.watch(ventasEntreProvider((_iso(_desde), _iso(_hasta))));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Imprimir', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Text('Hojas de registro con el formato oficial. Lo rayado se llena a mano.',
            style: TextStyle(color: VendedorTema.mutado, fontSize: 13)),
        const SizedBox(height: 14),
        Tarjeta(
          child: Row(
            children: [
              Expanded(child: _Campo(etiqueta: 'Desde', fecha: _desde, onTap: () => _elegir(true))),
              const SizedBox(width: 12),
              Expanded(child: _Campo(etiqueta: 'Hasta', fecha: _hasta, onTap: () => _elegir(false))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Tarjeta(
          child: ventas.when(
            loading: () => const Text('Contando ventas…', style: TextStyle(color: VendedorTema.mutado)),
            error: (error, _) => Text(error.toString(), style: const TextStyle(color: VendedorTema.error)),
            data: (lista) {
              final vigentes = lista.where((v) => !v.anulada).length;
              return Text(
                vigentes == 0
                    ? 'No hay ventas en este rango.'
                    : '$vigentes venta(s) vigente(s) en este rango. Se imprimen con el formato oficial.',
                style: const TextStyle(color: VendedorTema.mutado),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _ocupado ? null : _imprimir,
          icon: _ocupado
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.print_outlined),
          label: Text(_ocupado ? 'Preparando…' : 'Ver e imprimir hojas'),
        ),
        const SizedBox(height: 8),
        const Text('Desde la vista previa puedes imprimir o guardar el PDF.',
            textAlign: TextAlign.center, style: TextStyle(color: VendedorTema.mutado, fontSize: 12)),
      ],
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo({required this.etiqueta, required this.fecha, required this.onTap});

  final String etiqueta;
  final DateTime fecha;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: etiqueta),
        child: Text(_corta(fecha)),
      ),
    );
  }
}
