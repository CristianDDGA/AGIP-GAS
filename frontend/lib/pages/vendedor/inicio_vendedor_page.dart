import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/sesion_controller.dart';
import '../../controllers/ventas_controller.dart';
import '../../models/venta.dart';
import '../../utils/dinero.dart';

/// Inicio del vendedor: lo vendido hoy y el botón de nueva venta.
class InicioVendedorPage extends ConsumerWidget {
  const InicioVendedorPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ventas = ref.watch(ventasHoyProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('VEPAGAS'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(sesionProvider.notifier).cerrar(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(ventasHoyProvider.future),
        child: ventas.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ListView(
            children: [
              const SizedBox(height: 80),
              Center(child: Text(error.toString(), textAlign: TextAlign.center)),
              const SizedBox(height: 12),
              Center(child: OutlinedButton(
                onPressed: () => ref.invalidate(ventasHoyProvider),
                child: const Text('Reintentar'),
              )),
            ],
          ),
          data: (lista) => _Contenido(ventas: lista),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/venta/nueva'),
        icon: const Icon(Icons.add),
        label: const Text('Nueva venta'),
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({required this.ventas});

  final List<Venta> ventas;

  @override
  Widget build(BuildContext context) {
    final vigentes = ventas.where((v) => !v.anulada).toList();
    final total = vigentes.fold<int>(0, (suma, v) => suma + v.totalCentavos);
    final tanques = vigentes.fold<int>(0, (suma, v) => suma + v.cantidad);
    final efectivo = vigentes.where((v) => v.formaPago == 'Efectivo').fold<int>(0, (s, v) => s + v.totalCentavos);
    final transferencia = total - efectivo;
    final tema = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Vendido hoy', style: tema.titleMedium),
        Text(formatoDolares(total), style: tema.displaySmall),
        const SizedBox(height: 8),
        Text('$tanques tanques · Efectivo ${formatoDolares(efectivo)} · Transferencia ${formatoDolares(transferencia)}'),
        const SizedBox(height: 24),
        Text('Ventas de hoy', style: tema.titleMedium),
        const SizedBox(height: 8),
        if (ventas.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Todavía no hay ventas hoy. Pulsa "Nueva venta" para empezar.'),
          ),
        for (final v in ventas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Hoja ${v.hoja} · fila ${v.fila} · ${v.cedula}',
                style: v.anulada ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
            subtitle: Text('${v.cantidad} tanque(s) · ${v.formaPago}${v.anulada ? ' · ANULADA' : ''}'),
            trailing: Text(formatoDolares(v.totalCentavos)),
          ),
      ],
    );
  }
}
