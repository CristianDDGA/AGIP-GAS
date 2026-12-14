import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../services/api_exception.dart';
import '../../utils/descarga.dart';

String _fechaIso(DateTime f) => '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

class ReportesAdminPage extends ConsumerStatefulWidget {
  const ReportesAdminPage({super.key});

  @override
  ConsumerState<ReportesAdminPage> createState() => _ReportesAdminPageState();
}

class _ReportesAdminPageState extends ConsumerState<ReportesAdminPage> {
  late DateTime _desde;
  late DateTime _hasta;
  bool _ocupado = false;
  String? _error;
  String? _mensaje;

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _desde = DateTime(hoy.year, hoy.month, 1);
    _hasta = DateTime(hoy.year, hoy.month, hoy.day);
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

  Future<void> _ejecutar(Future<void> Function(String token, String desde, String hasta) accion) async {
    setState(() {
      _ocupado = true;
      _error = null;
      _mensaje = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      await accion(token, _fechaIso(_desde), _fechaIso(_hasta));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _csv() => _ejecutar((token, desde, hasta) async {
        final bytes = await ref.read(adminServiceProvider).reporteCsv(token, desde, hasta);
        descargarArchivo('ventas_${desde}_$hasta.csv', bytes, 'text/csv');
      });

  void _pdf() => _ejecutar((token, desde, hasta) async {
        final bytes = await ref.read(adminServiceProvider).hojasPdf(token, desde, hasta);
        descargarArchivo('hojas_${desde}_$hasta.pdf', bytes, 'application/pdf');
      });

  void _drive() => _ejecutar((token, desde, hasta) async {
        final subidas = await ref.read(adminServiceProvider).subirHojasADrive(token, desde, hasta);
        if (mounted) setState(() => _mensaje = 'Se subieron $subidas hojas a Google Drive.');
      });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      children: [
        Text('Elige el rango de fechas y descarga el reporte o sube las hojas a Google Drive.',
            style: tema.textTheme.bodyMedium),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _ocupado ? null : () => _elegir(true),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Desde ${_fechaIso(_desde)}'),
            ),
            OutlinedButton.icon(
              onPressed: _ocupado ? null : () => _elegir(false),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Hasta ${_fechaIso(_hasta)}'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: _ocupado ? null : _csv,
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('Descargar CSV'),
            ),
            FilledButton.icon(
              onPressed: _ocupado ? null : _pdf,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Descargar hojas PDF'),
            ),
            OutlinedButton.icon(
              onPressed: _ocupado ? null : _drive,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Subir hojas a Drive'),
            ),
          ],
        ),
        if (_ocupado) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
        ],
        if (_mensaje != null) ...[
          const SizedBox(height: 16),
          Text(_mensaje!),
        ],
      ],
    );
  }
}
