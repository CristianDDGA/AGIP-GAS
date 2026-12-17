import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/sesion_controller.dart';
import '../../controllers/ventas_controller.dart';
import '../../data/repositorio_ventas.dart';
import '../../models/venta.dart';
import '../../services/ventas_service.dart';
import '../../utils/dinero.dart';
import '../../utils/vendedor_tema.dart';

const _diasSemana = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
    'octubre', 'noviembre', 'diciembre'];
const _filasPorHoja = 20;

/// Inicio del vendedor: lo vendido hoy, la hoja que sigue y las últimas filas.
class InicioVendedorPage extends ConsumerWidget {
  const InicioVendedorPage({super.key, required this.alVender, required this.alImprimir});

  final VoidCallback alVender;
  final VoidCallback alImprimir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nombre = ref.watch(sesionProvider).value?.nombre ?? '';
    final ventas = ref.watch(ventasHoyProvider);
    final precio = ref.watch(configuracionProvider).value?.precioCentavos;
    final avisos = ref.watch(avisosProvider).value ?? const <AvisoVenta>[];
    final ahora = DateTime.now();
    final fechaLarga = '${_diasSemana[ahora.weekday - 1]} ${ahora.day} de ${_meses[ahora.month - 1]}';

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ventasHoyProvider);
        await ref.read(ventasHoyProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hola, $nombre', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Text(fechaLarga, style: const TextStyle(color: VendedorTema.mutado, fontSize: 13)),
          const SizedBox(height: 14),
          ventas.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Column(
              children: [
                Text(error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(ventasHoyProvider),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
            data: (lista) => _Contenido(
              ventas: lista,
              precio: precio,
              alVender: alVender,
              alImprimir: alImprimir,
              avisos: avisos,
              alLeerAviso: (id) async {
                final repositorio = await ref.read(repositorioProvider.future);
                await repositorio.cerrarAviso(id);
                ref.invalidate(avisosProvider);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({
    required this.ventas,
    required this.precio,
    required this.alVender,
    required this.alImprimir,
    required this.avisos,
    required this.alLeerAviso,
  });

  final List<Venta> ventas;
  final int? precio;
  final VoidCallback alVender;
  final VoidCallback alImprimir;
  final List<AvisoVenta> avisos;
  final Future<void> Function(String id) alLeerAviso;

  @override
  Widget build(BuildContext context) {
    final vigentes = ventas.where((v) => !v.anulada).toList();
    final total = vigentes.fold<int>(0, (s, v) => s + v.totalCentavos);
    final tanques = vigentes.fold<int>(0, (s, v) => s + v.cantidad);
    final efectivo = vigentes.where((v) => v.formaPago == 'Efectivo').fold<int>(0, (s, v) => s + v.totalCentavos);
    final transferencia = total - efectivo;

    final hojaActual = ventas.isEmpty ? 1 : ventas.map((v) => v.hoja).reduce((a, b) => a > b ? a : b);
    final deLaHoja = ventas.where((v) => v.hoja == hojaActual).toList();
    // Una cédula es una sola línea aunque tenga varias compras, y las anuladas no ocupan lugar.
    final lineas = agruparLineas(deLaHoja);
    final ocupadas = lineas.length;
    final items = <_ItemHoja>[
      for (final l in lineas)
        _ItemHoja(
          fila: l.fila,
          cedula: l.cedula,
          cantidad: l.cantidad,
          totalCentavos: l.totalCentavos,
          forma: l.formasPago,
        ),
      for (final v in deLaHoja.where((v) => v.anulada))
        _ItemHoja(
          fila: v.fila,
          cedula: v.cedula,
          cantidad: v.cantidad,
          totalCentavos: v.totalCentavos,
          forma: v.formaPago,
          anulada: true,
        ),
    ]..sort((a, b) {
        final porFila = b.fila.compareTo(a.fila);
        if (porFila != 0) return porFila;
        return (a.anulada ? 1 : 0) - (b.anulada ? 1 : 0);
      });
    final recientes = items.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [VendedorTema.rojo, VendedorTema.rojoOscuro],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Vendido hoy', style: TextStyle(color: Colors.white, fontSize: 13)),
                    Text(formatoDolares(total),
                        style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
                    Text('$tanques tanque(s)', style: const TextStyle(color: Colors.white, fontSize: 13)),
                    if (precio != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Text('Precio oficial ${formatoDolares(precio!)}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
              ),
              // Aro amarillo decorativo, encima del fondo rojo, como en el prototipo.
              Positioned(
                right: -40,
                bottom: -90,
                child: Opacity(
                  opacity: 0.9,
                  child: Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: VendedorTema.amarillo, width: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _Dato(titulo: 'Efectivo', valor: formatoDolares(efectivo), icono: Icons.payments_outlined)),
            const SizedBox(width: 12),
            Expanded(child: _Dato(titulo: 'Transferencia', valor: formatoDolares(transferencia), icono: Icons.account_balance_outlined)),
          ],
        ),
        const SizedBox(height: 12),
        for (final aviso in avisos) ...[
          _TarjetaAviso(aviso: aviso, alLeer: () => alLeerAviso(aviso.id)),
          const SizedBox(height: 12),
        ],
        Tarjeta(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Hoja Nro. $hojaActual',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFFF0EEF2), borderRadius: BorderRadius.circular(20)),
                    child: Text('$ocupadas / $_filasPorHoja', style: const TextStyle(fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ocupadas / _filasPorHoja,
                  minHeight: 10,
                  backgroundColor: const Color(0xFFECE9EE),
                  color: VendedorTema.amarillo,
                ),
              ),
              const SizedBox(height: 8),
              if (recientes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Todavía no hay ventas hoy.', textAlign: TextAlign.center,
                      style: TextStyle(color: VendedorTema.mutado)),
                ),
              for (final item in recientes) _FilaVenta(item: item),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: alVender,
                icon: const Icon(Icons.add),
                label: const Text('Nueva venta'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: alImprimir,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Ver hoja para imprimir'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.titulo, required this.valor, required this.icono});

  final String titulo;
  final String valor;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Tarjeta(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: const Color(0xFFFDF3B8), borderRadius: BorderRadius.circular(12)),
            child: Icon(icono, color: VendedorTema.tinta),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(color: VendedorTema.mutado, fontSize: 12)),
                Text(valor, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lo que se muestra en cada fila de la hoja: una línea vigente (cédula con sus compras sumadas) o una anulada.
class _ItemHoja {
  const _ItemHoja({
    required this.fila,
    required this.cedula,
    required this.cantidad,
    required this.totalCentavos,
    required this.forma,
    this.anulada = false,
  });

  final int fila;
  final String cedula;
  final int cantidad;
  final int totalCentavos;
  final String forma;
  final bool anulada;
}

class _FilaVenta extends StatelessWidget {
  const _FilaVenta({required this.item});

  final _ItemHoja item;

  @override
  Widget build(BuildContext context) {
    final anulada = item.anulada;
    final estilo = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: anulada ? VendedorTema.error : VendedorTema.tinta,
      decoration: anulada ? TextDecoration.lineThrough : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: VendedorTema.tinta, borderRadius: BorderRadius.circular(10)),
            child: Text('${item.fila}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.cedula, style: estilo),
                Text(
                  '${item.cantidad} tanque(s) · ${item.forma}${anulada ? ' · ANULADA' : ''}',
                  style: const TextStyle(color: VendedorTema.mutado, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(formatoDolares(item.totalCentavos), style: estilo),
        ],
      ),
    );
  }
}

/// Aviso del vendedor: la venta cambió de fila o el servidor no la guardó.
class _TarjetaAviso extends StatelessWidget {
  const _TarjetaAviso({required this.aviso, required this.alLeer});

  final AvisoVenta aviso;
  final VoidCallback alLeer;

  @override
  Widget build(BuildContext context) {
    final texto = aviso.tipo == 'fila'
        ? 'La venta de la cédula ${aviso.cedula} quedó en la fila ${aviso.fila} de la hoja ${aviso.hoja}'
            '${aviso.filaAnterior != null ? ' (antes era la ${aviso.filaAnterior})' : ''}. '
            'Escríbala en esa fila de la hoja impresa.'
        : 'No se guardó la venta de la cédula ${aviso.cedula}: ${aviso.mensaje}. Avise al administrador.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8D6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VendedorTema.amarillo),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(texto, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: alLeer, child: const Text('Entendido')),
          ),
        ],
      ),
    );
  }
}
