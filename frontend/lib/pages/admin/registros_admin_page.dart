import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../models/venta.dart';
import '../../services/api_exception.dart';
import '../../utils/admin_tema.dart';
import '../../widgets/aviso.dart';
import '../../utils/descarga.dart';
import 'modales_admin.dart';

/// Una hoja del día para un vendedor: sus filas (incluidas las anuladas, como en el formato oficial).
class _Hoja {
  _Hoja(this.fecha, this.vendedorId, this.hoja);

  final String fecha;
  final int vendedorId;
  final int hoja;
  final List<Venta> ventas = [];

  int get filas => ventas.where((v) => !v.anulada).map((v) => v.fila).toSet().length;
  int get total => ventas.where((v) => !v.anulada).fold(0, (s, v) => s + v.totalCentavos);
}

class RegistrosAdminPage extends ConsumerStatefulWidget {
  const RegistrosAdminPage({super.key});

  @override
  ConsumerState<RegistrosAdminPage> createState() => _RegistrosAdminPageState();
}

class _RegistrosAdminPageState extends ConsumerState<RegistrosAdminPage> {
  late DateTime _desde;
  late DateTime _hasta;
  int? _vendedorId;
  List<Venta> _ventas = [];
  int _paginaHojas = 0;
  static const _porPagina = 10;
  bool _cargando = true;
  bool _ocupado = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _desde = DateTime(hoy.year, hoy.month, 1);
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
      _paginaHojas = 0;
    });
    try {
      final lista = await ref.read(adminServiceProvider).ventas(
            _token,
            fechaIso(_desde),
            fechaIso(_hasta),
            vendedorId: _vendedorId,
          );
      if (mounted) {
        setState(() {
          _ventas = lista;
        });
      }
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

  List<_Hoja> _hojas() {
    final mapa = <String, _Hoja>{};
    for (final v in _ventas) {
      final clave = '${v.fechaVenta}|${v.vendedorId}|${v.hoja}';
      mapa.putIfAbsent(clave, () => _Hoja(v.fechaVenta, v.vendedorId, v.hoja)).ventas.add(v);
    }
    return mapa.values.toList()
      ..sort((a, b) {
        if (a.fecha != b.fecha) return a.fecha.compareTo(b.fecha);
        if (a.vendedorId != b.vendedorId) return a.vendedorId.compareTo(b.vendedorId);
        return a.hoja.compareTo(b.hoja);
      });
  }

  /// Vista previa del PDF del rango, dentro de un modal.
  Future<void> _vistaPrevia() async {
    final desde = fechaIso(_desde);
    final hasta = fechaIso(_hasta);
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(adminServiceProvider).hojasPdf(_token, desde, hasta);
      if (!mounted) return;
      await mostrarVistaPrevia(
        context,
        titulo: 'Hojas del $desde al $hasta',
        bytes: bytes,
        descargar: () => descargarArchivo('hojas_${desde}_$hasta.pdf', bytes, 'application/pdf'),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _excel() async {
    final desde = fechaIso(_desde);
    final hasta = fechaIso(_hasta);
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(adminServiceProvider).hojasExcel(_token, desde, hasta);
      descargarArchivo('hojas_${desde}_$hasta.xlsx', bytes,
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      if (mounted) avisarExito(context, 'Descarga lista', 'Se descargaron las hojas en Excel, una por pestaña.');
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _drive(int cantidad) async {
    final desde = fechaIso(_desde);
    final hasta = fechaIso(_hasta);
    final ok = await confirmar(
      context,
      titulo: 'Subir hojas a Google Drive',
      mensaje: 'Se subirán $cantidad ${cantidad == 1 ? 'hoja' : 'hojas'} del $desde al $hasta a la carpeta '
          'AGIP-GAS Reportes de tu Google Drive, en PDF y en Excel. Si ya existían, se reemplazan.',
      aceptar: 'Subir',
    );
    if (!ok || !mounted) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final subidas = await ref.read(adminServiceProvider).subirHojasADrive(_token, desde, hasta);
      if (mounted) avisarExito(context, 'Subida a Drive', 'Se subieron $subidas ${subidas == 1 ? 'hoja' : 'hojas'} a Google Drive.');
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Anula una venta desde el modal de la hoja y recarga el listado.
  Future<void> _anular(Venta venta) async {
    try {
      final estado = await ref.read(adminServiceProvider).anularVenta(_token, venta.id);
      if (mounted) avisarExito(context, estado == 'ya_anulada' ? 'Sin cambios' : 'Venta anulada', estado == 'ya_anulada' ? 'Esa venta ya estaba anulada.' : 'La venta quedó marcada como anulada en la hoja.');
      await _cargar();
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    }
  }

  Future<void> _respaldar() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final archivo = await ref.read(adminServiceProvider).respaldar(_token);
      if (mounted) {
        avisarExito(context, 'Respaldo guardado', 'Se guardó $archivo en la carpeta AGIP-GAS Respaldos de tu Drive.');
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _reintentarFotos() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final r = await ref.read(adminServiceProvider).reintentarFotosDrive(_token);
      if (mounted) {
        avisarExito(context, 'Fotos en Drive', 'Fotos subidas: ${r.subidos}. Pendientes: ${r.pendientes}.');
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = ref.watch(vendedoresAdminProvider).value ?? const [];
    final nombres = {for (final v in lista) v.id: v.nombre};
    final vigentes = _ventas.where((v) => !v.anulada);
    final recaudado = vigentes.fold<int>(0, (s, v) => s + v.totalCentavos);
    final tanques = vigentes.fold<int>(0, (s, v) => s + v.cantidad);
    final transferencia = vigentes
        .where((v) => v.formaPago == 'Transferencia')
        .fold<int>(0, (s, v) => s + v.totalCentavos);
    final anuladas = _ventas.where((v) => v.anulada).length;
    final hojas = _hojas();
    final hojasPagina = hojas.skip(_paginaHojas * _porPagina).take(_porPagina).toList();
    final numeroHojas = hojas.length;
    final textoHojas = numeroHojas == 1 ? 'hoja' : 'hojas';

    return ListView(
      children: [
        CuadriculaKpi(hijos: [
          KpiTarjeta(titulo: 'Recaudado', valor: dolares(recaudado)),
          KpiTarjeta(titulo: 'Tanques vendidos', valor: '$tanques'),
          KpiTarjeta(titulo: 'Por transferencia', valor: dolares(transferencia)),
          KpiTarjeta(titulo: 'Anuladas', valor: '$anuladas'),
        ]),
        const SizedBox(height: 16),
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
                        for (final v in lista) DropdownMenuItem<int?>(value: v.id, child: Text(v.nombre)),
                      ],
                      onChanged: (id) {
                        setState(() => _vendedorId = id);
                        _cargar();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _cargando ? 'Cargando…' : '$numeroHojas $textoHojas · ${vigentes.length} registros · ${dolares(recaudado)}',
                style: const TextStyle(color: AdminTema.mutado),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _ocupado || numeroHojas == 0 ? null : _vistaPrevia,
                    icon: const Icon(Icons.print_outlined),
                    label: Text('Imprimir $numeroHojas $textoHojas'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _ocupado || numeroHojas == 0 ? null : _excel,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Descargar Excel'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _ocupado || numeroHojas == 0 ? null : () => _drive(numeroHojas),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Subir a Drive'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _ocupado ? null : _reintentarFotos,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar fotos pendientes'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _ocupado ? null : _respaldar,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Respaldar ahora'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Imprimir, Excel y Drive incluyen a todos los vendedores del rango.',
                style: TextStyle(color: AdminTema.mutado, fontSize: 13),
              ),
              if (_ocupado) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AdminTema.error)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (numeroHojas == 0 && !_cargando)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: AdminTema.tarjeta(),
            child: const Text('No hay registros con esos filtros.', textAlign: TextAlign.center),
          )
        else
          TablaAdmin(
            encabezados: const ['Fecha', 'Vendedor', 'Hoja', 'Filas', 'Total', ''],
            filas: [
              for (final h in hojasPagina)
                [
                  Text(fechaCorta(h.fecha)),
                  Text(nombres[h.vendedorId] ?? 'Vendedor ${h.vendedorId}'),
                  Text('${h.hoja}'),
                  Text('${h.filas}'),
                  Text(dolares(h.total)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: () => mostrarHoja(
                        context,
                        fecha: h.fecha,
                        vendedor: nombres[h.vendedorId] ?? 'Vendedor ${h.vendedorId}',
                        hoja: h.hoja,
                        ventas: h.ventas,
                        onAnular: _anular,
                      ),
                      child: const Text('Ver'),
                    ),
                  ),
                ],
            ],
          ),
        PaginadorAdmin(
          total: hojas.length,
          pagina: _paginaHojas,
          porPagina: _porPagina,
          onPagina: (p) => setState(() => _paginaHojas = p),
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

