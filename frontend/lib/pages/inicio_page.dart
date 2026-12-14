import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/sesion_controller.dart';
import '../utils/admin_tema.dart';
import 'admin/admin_shell_page.dart';
import 'vendedor/inicio_vendedor_page.dart';

/// Pantalla de inicio. Las funciones de venta y de administración se agregan en los siguientes pasos.
class InicioPage extends ConsumerWidget {
  const InicioPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionProvider).value;
    if (sesion != null && sesion.esVendedor) return const InicioVendedorPage();
    if (sesion != null && sesion.esAdmin) {
      return Theme(data: AdminTema.tema(Theme.of(context)), child: const AdminShellPage());
    }
    final esAdmin = sesion?.esAdmin ?? false;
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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            esAdmin
                ? 'Hola, ${sesion?.nombre}. Panel del administrador (próximamente).'
                : 'Hola, ${sesion?.nombre}. Registro de ventas (próximamente).',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
    );
  }
}
