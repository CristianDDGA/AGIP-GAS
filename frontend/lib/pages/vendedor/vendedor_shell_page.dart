import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/sesion_controller.dart';
import '../../controllers/ventas_controller.dart';
import 'historial_vendedor_page.dart';
import 'imprimir_vendedor_page.dart';
import 'inicio_vendedor_page.dart';
import 'nueva_venta_page.dart';

/// Estructura de la app del vendedor: Inicio, Venta, Imprimir e Historial, con la barra inferior del prototipo.
class VendedorShellPage extends ConsumerStatefulWidget {
  const VendedorShellPage({super.key});

  @override
  ConsumerState<VendedorShellPage> createState() => _VendedorShellPageState();
}

class _VendedorShellPageState extends ConsumerState<VendedorShellPage> with WidgetsBindingObserver {
  int _indice = 0;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Envía lo pendiente al abrir y cada minuto, sin que el vendedor lo note.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sincronizar());
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => _sincronizar());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _sincronizar();
  }

  void _sincronizar() {
    if (!mounted) return;
    unawaited(ref.read(sincronizacionProvider).ejecutar());
  }

  /// Cambia de pestaña, recarga las ventas y aprovecha para enviar lo pendiente.
  void _irA(int i) {
    ref.invalidate(ventasHoyProvider);
    ref.invalidate(ventasEntreProvider);
    setState(() => _indice = i);
    _sincronizar();
  }

  @override
  Widget build(BuildContext context) {
    final nombre = ref.watch(sesionProvider).value?.nombre ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image(image: AssetImage('assets/logo_marca.png'), height: 40),
              SizedBox(width: 9),
              Image(image: AssetImage('assets/logo_nombre.png'), height: 15),
            ],
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(3),
          child: ColoredBox(color: Color(0xFFF8D818), child: SizedBox(height: 3, width: double.infinity)),
        ),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE4E2E6)),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: const Color(0xFFC0183F),
                    child: Text(nombre.isEmpty ? '?' : nombre[0].toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                  const SizedBox(width: 8),
                  Text(nombre, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(sesionProvider.notifier).cerrar(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _indice,
        children: [
          InicioVendedorPage(
            alVender: () => _irA(1),
            alImprimir: () => _irA(2),
          ),
          NuevaVentaPage(alVolverInicio: () => _irA(0)),
          const ImprimirVendedorPage(),
          const HistorialVendedorPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indice,
        onDestinationSelected: _irA,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Inicio'),
          NavigationDestination(
              icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: 'Venta'),
          NavigationDestination(icon: Icon(Icons.print_outlined), selectedIcon: Icon(Icons.print), label: 'Imprimir'),
          NavigationDestination(icon: Icon(Icons.history), selectedIcon: Icon(Icons.history), label: 'Historial'),
        ],
      ),
    );
  }
}
