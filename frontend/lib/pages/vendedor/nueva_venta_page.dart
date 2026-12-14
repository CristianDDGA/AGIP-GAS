import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../controllers/sesion_controller.dart';
import '../../controllers/ventas_controller.dart';
import '../../models/configuracion.dart';
import '../../models/venta.dart';
import '../../services/api_exception.dart';
import '../../services/ventas_service.dart';
import '../../utils/cedula.dart';
import '../../utils/dinero.dart';

const _maximoTanques = 4;

class NuevaVentaPage extends ConsumerStatefulWidget {
  const NuevaVentaPage({super.key});

  @override
  ConsumerState<NuevaVentaPage> createState() => _NuevaVentaPageState();
}

class _NuevaVentaPageState extends ConsumerState<NuevaVentaPage> {
  final _cedula = TextEditingController();
  int _cantidad = 1;
  String _formaPago = 'Efectivo';
  XFile? _foto;
  Uint8List? _fotoBytes;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _cedula.dispose();
    super.dispose();
  }

  /// Tanques que ya tiene hoy esta cédula (sin las anuladas).
  int _tanquesHoy(List<Venta> ventasHoy) => ventasHoy
      .where((v) => !v.anulada && v.cedula == _cedula.text)
      .fold(0, (suma, v) => suma + v.cantidad);

  /// Mensaje que explica por qué no se puede guardar todavía (nunca deja un botón sin motivo).
  String? _motivoBloqueo(Configuracion? config, List<Venta> ventasHoy) {
    if (!esCedula(_cedula.text)) return 'Falta: una cédula válida (10 dígitos).';
    if (_tanquesHoy(ventasHoy) + _cantidad > _maximoTanques) {
      return 'Esta cédula ya tiene ${_tanquesHoy(ventasHoy)} tanque(s) hoy: no puede pasar de $_maximoTanques.';
    }
    if (config == null || config.precioCentavos == null) return 'No hay precio vigente. Avisa al administrador.';
    if (_formaPago == 'Transferencia' && _foto == null) return 'Falta: la foto del comprobante.';
    return null;
  }

  Future<void> _elegirFoto() async {
    final imagen = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (imagen == null) return;
    final bytes = await imagen.readAsBytes();
    setState(() {
      _foto = imagen;
      _fotoBytes = bytes;
    });
  }

  Future<void> _guardar(Configuracion config, PosicionHoja posicion) async {
    final precio = config.precioCentavos!;
    final total = precio * _cantidad;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Confirmar venta'),
        content: Text(
          'Cédula ${_cedula.text}\n'
          '$_cantidad tanque(s) · $_formaPago\n'
          'Total ${formatoDolares(total)}\n\n'
          'Una vez guardada no se edita; si hay un error se anula.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Corregir')),
          FilledButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (confirmado != true) return;

    setState(() {
      _guardando = true;
      _error = null;
    });
    final token = ref.read(sesionProvider).value!.token;
    final servicio = ref.read(ventasServiceProvider);
    final id = const Uuid().v4();
    final hashFoto = _fotoBytes == null ? null : sha256.convert(_fotoBytes!).toString();
    try {
      final resultados = await servicio.enviarLote(token, [
        {
          'id': id,
          'cedula': _cedula.text,
          'cantidad': _cantidad,
          'forma_pago': _formaPago,
          'precio_centavos': precio,
          'fecha': _fechaHoy(),
          'hoja': posicion.hoja,
          'fila': posicion.fila,
          if (hashFoto != null) 'sha256': hashFoto,
        }
      ]);
      final resultado = resultados.first;
      if (resultado.estado == 'rechazada') {
        if (mounted) setState(() => _error = resultado.mensaje ?? 'La venta no se pudo guardar.');
        return;
      }
      var avisoFoto = '';
      if (_formaPago == 'Transferencia' && _fotoBytes != null) {
        try {
          await servicio.subirFoto(token, id, _fotoBytes!);
        } on ApiException catch (error) {
          avisoFoto = '\n\nLa foto no se subió todavía: ${error.mensaje}';
        }
      }
      ref.invalidate(ventasHoyProvider);
      if (!mounted) return;
      await _mostrarRegistrada(posicion, avisoFoto);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _mostrarRegistrada(PosicionHoja posicion, String aviso) {
    return showDialog<void>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Venta registrada'),
        content: Text(
          'Escriba en la hoja ${posicion.hoja}, fila ${posicion.fila}:\n'
          'cédula ${_cedula.text}, $_cantidad tanque(s).\n\n'
          'Complete a mano: nombres y apellidos, dirección y firma.$aviso',
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(contexto), child: const Text('Entendido'))],
      ),
    );
  }

  String _fechaHoy() {
    final ahora = DateTime.now();
    return '${ahora.year.toString().padLeft(4, '0')}-'
        '${ahora.month.toString().padLeft(2, '0')}-${ahora.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final configuracion = ref.watch(configuracionProvider);
    final ventasHoy = ref.watch(ventasHoyProvider);
    final tema = Theme.of(context).textTheme;

    final listo = configuracion.value != null && ventasHoy.value != null;
    final posicion = siguientePosicion(ventasHoy.value ?? const []);
    final motivo = listo ? _motivoBloqueo(configuracion.value, ventasHoy.value!) : 'Cargando…';
    final precio = configuracion.value?.precioCentavos;
    final total = precio == null ? null : precio * _cantidad;

    return Scaffold(
      appBar: AppBar(title: const Text('Nueva venta')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hoja ${posicion.hoja} · fila ${posicion.fila}', style: tema.titleMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _cedula,
            keyboardType: TextInputType.number,
            maxLength: 10,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Cédula del cliente',
              helperText: 'Compare la cédula con el documento del cliente.',
              errorText: _cedula.text.length == 10 && !esCedula(_cedula.text) ? 'Cédula no válida: revise los dígitos' : null,
            ),
          ),
          const SizedBox(height: 16),
          Text('Cantidad de tanques', style: tema.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (var n = 1; n <= _maximoTanques; n++)
                ChoiceChip(
                  label: Text('$n'),
                  selected: _cantidad == n,
                  onSelected: (_) => setState(() => _cantidad = n),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Efectivo', label: Text('Efectivo')),
              ButtonSegment(value: 'Transferencia', label: Text('Transferencia')),
            ],
            selected: {_formaPago},
            onSelectionChanged: (seleccion) => setState(() => _formaPago = seleccion.first),
          ),
          if (_formaPago == 'Transferencia') ...[
            const SizedBox(height: 16),
            if (configuracion.value != null) ...[
              Text('Transferir a: ${configuracion.value!.cuenta.banco} · ${configuracion.value!.cuenta.tipo}'),
              Text('Cuenta ${configuracion.value!.cuenta.numero} · ${configuracion.value!.cuenta.titular}'),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _elegirFoto,
              icon: const Icon(Icons.photo_camera),
              label: Text(_foto == null ? 'Elegir foto del comprobante' : 'Cambiar foto'),
            ),
            const SizedBox(height: 4),
            const Text('La foto no garantiza que el dinero llegó: confírmelo en la cuenta.'),
          ],
          const SizedBox(height: 24),
          Text(total == null ? 'Total: —' : 'Total ${formatoDolares(total)}', style: tema.headlineMedium),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (motivo == null && !_guardando)
                ? () => _guardar(configuracion.value!, posicion)
                : null,
            child: _guardando
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Guardar venta'),
          ),
          if (motivo != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(motivo, style: tema.bodySmall),
            ),
        ],
      ),
    );
  }
}
