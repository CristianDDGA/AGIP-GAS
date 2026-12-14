import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../services/admin_service.dart';
import '../../services/api_exception.dart';
import '../../utils/admin_tema.dart';
import '../../widgets/aviso.dart';
import 'modales_admin.dart';

const _porPagina = 10;

/// Comprobantes de transferencia: fotos pendientes de Drive o ya copiadas, con filtros y paginación.
class ComprobantesAdminPage extends ConsumerStatefulWidget {
  const ComprobantesAdminPage({super.key});

  @override
  ConsumerState<ComprobantesAdminPage> createState() => _ComprobantesAdminPageState();
}

class _ComprobantesAdminPageState extends ConsumerState<ComprobantesAdminPage> {
  late DateTime _desde;
  late DateTime _hasta;
  int? _vendedorId;
  List<ComprobanteResumen> _lista = [];
  bool _cargando = true;
  String? _error;
  int _pagina = 0;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _desde = DateTime(hoy.year, hoy.month, hoy.day).subtract(const Duration(days: 6));
    _hasta = DateTime(hoy.year, hoy.month, hoy.day);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cargar();
    });
  }

  String get _token => ref.read(sesionProvider).value!.token;

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
      _pagina = 0;
    });
    try {
      final lista = await ref.read(adminServiceProvider).comprobantes(
            _token,
            fechaIso(_desde),
            fechaIso(_hasta),
          );
      if (mounted) setState(() => _lista = lista);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha(bool inicio) async {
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
    _cargar();
  }

  Future<void> _verFoto(String ventaId) async {
    try {
      final bytes = await ref.read(adminServiceProvider).fotoComprobante(_token, ventaId);
      if (mounted) await mostrarFoto(context, bytes);
    } on ApiException catch (error) {
      if (mounted) await avisarError(context, error.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vendedores = ref.watch(vendedoresAdminProvider).value ?? const [];
    final nombres = {for (final v in vendedores) v.id: v.nombre};
    final visibles = _lista.where((c) => _vendedorId == null || c.vendedorId == _vendedorId).toList();
    final pagina = visibles.skip(_pagina * _porPagina).take(_porPagina).toList();
    final enDrive = visibles.where((c) => c.estado == 'subido').length;
    final pendientes = visibles.length - enDrive;

    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: AdminTema.tarjeta(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  _CampoFecha(etiqueta: 'Desde', fecha: _desde, onTap: () => _elegirFecha(true)),
                  _CampoFecha(etiqueta: 'Hasta', fecha: _hasta, onTap: () => _elegirFecha(false)),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<int?>(
                      initialValue: _vendedorId,
                      decoration: const InputDecoration(labelText: 'Vendedor'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Todos')),
                        for (final v in vendedores) DropdownMenuItem<int?>(value: v.id, child: Text(v.nombre)),
                      ],
                      onChanged: (id) => setState(() {
                        _vendedorId = id;
                        _pagina = 0;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _cargando
                    ? 'Cargando…'
                    : '${visibles.length} comprobantes · $pendientes pendientes de Drive · $enDrive en Drive',
                style: const TextStyle(color: AdminTema.mutado),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AdminTema.error)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (visibles.isEmpty && !_cargando)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: AdminTema.tarjeta(),
            child: const Text('No hay comprobantes en este rango.', textAlign: TextAlign.center),
          )
        else
          TablaAdmin(
            encabezados: const ['Fecha', 'Vendedor', 'Cédula', 'Total', 'Estado', 'Foto'],
            filas: [
              for (final c in pagina)
                [
                  Text(fechaCorta(c.fechaVenta)),
                  Text(nombres[c.vendedorId] ?? 'Vendedor ${c.vendedorId}'),
                  Text(c.cedula),
                  Text(dolares(c.totalCentavos)),
                  Text(c.anulada
                      ? 'Anulada'
                      : c.estado == 'subido'
                          ? 'En Drive'
                          : 'Pendiente de Drive'),
                  c.tieneFoto
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: () => _verFoto(c.ventaId),
                            child: const Text('Ver foto'),
                          ),
                        )
                      : const Text('En Drive'),
                ],
            ],
          ),
        PaginadorAdmin(
          total: visibles.length,
          pagina: _pagina,
          porPagina: _porPagina,
          onPagina: (p) => setState(() => _pagina = p),
        ),
      ],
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
    return SizedBox(
      width: 200,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: etiqueta,
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
          ),
          child: Text(fechaCorta(fechaIso(fecha))),
        ),
      ),
    );
  }
}
