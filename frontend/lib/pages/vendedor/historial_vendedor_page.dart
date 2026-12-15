import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/sesion_controller.dart';
import '../../controllers/ventas_controller.dart';
import '../../models/venta.dart';
import '../../services/api_exception.dart';
import '../../utils/dinero.dart';
import '../../utils/vendedor_tema.dart';

String _iso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

String _corta(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

/// Historial del vendedor: sus ventas entre dos fechas, con las anuladas tachadas.
class HistorialVendedorPage extends ConsumerStatefulWidget {
  const HistorialVendedorPage({super.key});

  @override
  ConsumerState<HistorialVendedorPage> createState() => _HistorialVendedorPageState();
}

class _HistorialVendedorPageState extends ConsumerState<HistorialVendedorPage> {
  late DateTime _desde;
  late DateTime _hasta;
  late Future<List<Venta>> _ventas;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _hasta = DateTime(hoy.year, hoy.month, hoy.day);
    _desde = _hasta.subtract(const Duration(days: 6));
    _ventas = _cargar();
  }

  Future<List<Venta>> _cargar() {
    final token = ref.read(sesionProvider).value!.token;
    return ref.read(ventasServiceProvider).ventasEntre(token, _iso(_desde), _iso(_hasta));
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
      _ventas = _cargar();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Mi historial', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Tarjeta(
          child: Row(
            children: [
              Expanded(child: _CampoFecha(etiqueta: 'Desde', fecha: _desde, onTap: () => _elegir(true))),
              const SizedBox(width: 12),
              Expanded(child: _CampoFecha(etiqueta: 'Hasta', fecha: _hasta, onTap: () => _elegir(false))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<Venta>>(
          future: _ventas,
          builder: (context, instantanea) {
            if (instantanea.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (instantanea.hasError) {
              final error = instantanea.error;
              return Text(error is ApiException ? error.mensaje : error.toString(),
                  style: const TextStyle(color: VendedorTema.error));
            }
            final lista = instantanea.data!..sort((a, b) => b.fechaVenta.compareTo(a.fechaVenta));
            final vigentes = lista.where((v) => !v.anulada).toList();
            final total = vigentes.fold<int>(0, (s, v) => s + v.totalCentavos);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${vigentes.length} venta(s) · ${formatoDolares(total)}',
                    style: const TextStyle(color: VendedorTema.mutado)),
                const SizedBox(height: 10),
                if (lista.isEmpty)
                  const Tarjeta(child: Text('No hay ventas en este rango.', textAlign: TextAlign.center)),
                if (lista.isNotEmpty)
                  Tarjeta(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(
                      children: [for (final v in lista) _FilaHistorial(venta: v)],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FilaHistorial extends StatelessWidget {
  const _FilaHistorial({required this.venta});

  final Venta venta;

  @override
  Widget build(BuildContext context) {
    final anulada = venta.anulada;
    final estilo = TextStyle(
      fontWeight: FontWeight.w700,
      color: anulada ? VendedorTema.error : VendedorTema.tinta,
      decoration: anulada ? TextDecoration.lineThrough : null,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: VendedorTema.linea))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${venta.cedula} · Hoja ${venta.hoja}, fila ${venta.fila}', style: estilo),
                Text(
                  '${_corta(DateTime.parse(venta.fechaVenta))} · ${venta.cantidad} tanque(s) · ${venta.formaPago}${anulada ? ' · ANULADA' : ''}',
                  style: const TextStyle(color: VendedorTema.mutado, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(formatoDolares(venta.totalCentavos), style: estilo),
        ],
      ),
    );
  }
}

class _CampoFecha extends StatelessWidget {
  const _CampoFecha({required this.etiqueta, required this.fecha, required this.onTap});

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
