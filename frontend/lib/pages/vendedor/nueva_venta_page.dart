import 'dart:typed_data';
import 'dart:async';
import 'dart:io' show File;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../controllers/ventas_controller.dart';
import '../../models/configuracion.dart';
import '../../models/venta.dart';


import '../../services/ventas_service.dart';
import '../../utils/cedula.dart';
import '../../utils/dinero.dart';
import '../../utils/vendedor_tema.dart';
import '../../widgets/aviso.dart';

const _maximoTanques = 4;

/// Resultado de una venta ya guardada: lo que el vendedor escribe en la hoja impresa.
class _Registro {
  const _Registro({required this.id, required this.hoja, required this.fila, required this.cedula, required this.cantidad});

  final String id;
  final int hoja;
  final int fila;
  final String cedula;
  final int cantidad;
}

class NuevaVentaPage extends ConsumerStatefulWidget {
  const NuevaVentaPage({super.key, required this.alVolverInicio});

  final VoidCallback alVolverInicio;

  @override
  ConsumerState<NuevaVentaPage> createState() => _NuevaVentaPageState();
}

class _NuevaVentaPageState extends ConsumerState<NuevaVentaPage> {
  final _cedula = TextEditingController();
  int _cantidad = 1;
  String _formaPago = 'Efectivo';
  Uint8List? _fotoBytes;
  bool _guardando = false;
  bool _anulando = false;
  String? _error;
  _Registro? _registro;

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
    if (_formaPago == 'Transferencia' && _fotoBytes == null) return 'Falta: la foto del comprobante.';
    return null;
  }

  Future<void> _elegirFoto() async {
    final origen = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (contexto) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto'),
              onTap: () => Navigator.pop(contexto, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(contexto, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (origen == null) return;
    try {
      // Se reduce la imagen para que quede por debajo de los 2 MB que acepta el servidor.
      final imagen = await ImagePicker().pickImage(
        source: origen,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (imagen == null) return;
      final bytes = await imagen.readAsBytes();
      try {
        await File(imagen.path).delete(); // no dejar una copia sin cifrar de la foto
      } catch (_) {}
      if (mounted) setState(() => _fotoBytes = bytes);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo abrir la cámara o la galería. Revisa los permisos de la app.');
    }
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
    if (confirmado != true || !mounted) return;

    setState(() {
      _guardando = true;
      _error = null;
    });
    // La venta se guarda en el teléfono primero: no depende de la conexión.
    final id = const Uuid().v4();
    final hashFoto = _fotoBytes == null ? null : sha256.convert(_fotoBytes!).toString();
    try {
      final repositorio = await ref.read(repositorioProvider.future);
      await repositorio.registrarVenta(
        payload: {
          'id': id,
          'cedula': _cedula.text,
          'cantidad': _cantidad,
          'forma_pago': _formaPago,
          'precio_centavos': precio,
          'fecha': _fechaHoy(),
          'hoja': posicion.hoja,
          'fila': posicion.fila,
          if (hashFoto != null) 'sha256': hashFoto,
        },
        foto: _formaPago == 'Transferencia' ? _fotoBytes : null,
      );
      ref.invalidate(ventasHoyProvider);
      if (!mounted) return;
      setState(() {
        _registro = _Registro(
          id: id,
          hoja: posicion.hoja,
          fila: posicion.fila,
          cedula: _cedula.text,
          cantidad: _cantidad,
        );
      });
      // Se envía en segundo plano; el vendedor no espera ni ve nada de esto.
      unawaited(ref.read(sincronizacionProvider).ejecutar());
    } catch (error) {
      if (mounted) setState(() => _error = 'No se pudo guardar la venta en el teléfono. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _anular() async {
    final registro = _registro;
    if (registro == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('Anular esta venta'),
        content: Text('La fila ${registro.fila} de la hoja ${registro.hoja} quedará marcada como ANULADA. '
            'Solo hazlo si la venta fue un error.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('Anular')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _anulando = true);
    try {
      final repositorio = await ref.read(repositorioProvider.future);
      await repositorio.anular(registro.id);
      ref.invalidate(ventasHoyProvider);
      unawaited(ref.read(sincronizacionProvider).ejecutar());
      if (mounted) await avisarExito(context, 'Venta anulada', 'La fila ${registro.fila} quedó marcada como anulada.');
      if (mounted) setState(() => _registro = null);
      if (mounted) _nueva();
    } catch (error) {
      if (mounted) await avisarError(context, 'No se pudo anular la venta en el teléfono. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _anulando = false);
    }
  }

  /// Vuelve a la venta en blanco para registrar otra.
  void _nueva() {
    setState(() {
      _cedula.clear();
      _cantidad = 1;
      _formaPago = 'Efectivo';
      _fotoBytes = null;
      _error = null;
      _registro = null;
    });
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
    final listo = configuracion.value != null && ventasHoy.value != null;
    final posicion = posicionParaCedula(ventasHoy.value ?? const [], _cedula.text);
    final yaTieneFila = (ventasHoy.value ?? const []).any((v) => !v.anulada && v.cedula == _cedula.text);

    if (_registro != null) return _resultado(_registro!);

    final motivo = listo ? _motivoBloqueo(configuracion.value, ventasHoy.value!) : 'Cargando…';
    final precio = configuracion.value?.precioCentavos;
    final total = precio == null ? null : precio * _cantidad;
    final cedulaValida = esCedula(_cedula.text);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Nueva venta', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text(
                  yaTieneFila
                      ? 'Esta cédula ya está en la fila Nro. ${posicion.fila} de la hoja ${posicion.hoja}: los tanques se suman.'
                      : 'Fila Nro. ${posicion.fila} de la hoja ${posicion.hoja}',
                  style: const TextStyle(color: VendedorTema.mutado, fontSize: 13)),
              const SizedBox(height: 14),
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PasoTitulo(numero: 1, titulo: 'Cliente'),
                    const SizedBox(height: 12),
                    const Text('Cédula', style: TextStyle(color: VendedorTema.mutado, fontSize: 13)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _cedula,
                      keyboardType: TextInputType.number,
                      maxLength: 10,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 24, letterSpacing: 2, fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(hintText: 'Ingrese los 10 dígitos', counterText: ''),
                    ),
                    const SizedBox(height: 6),
                    if (_cedula.text.length == 10)
                      Row(
                        children: [
                          Icon(cedulaValida ? Icons.check_circle : Icons.error,
                              size: 18, color: cedulaValida ? VendedorTema.ok : VendedorTema.error),
                          const SizedBox(width: 6),
                          Text(cedulaValida ? 'Cédula válida' : 'Cédula no válida: revise los dígitos',
                              style: TextStyle(color: cedulaValida ? VendedorTema.ok : VendedorTema.error)),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PasoTitulo(numero: 2, titulo: 'Cantidad de tanques'),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _BotonCantidad(
                          icono: Icons.remove,
                          onTap: _cantidad > 1 ? () => setState(() => _cantidad--) : null,
                        ),
                        Expanded(
                          child: Text('$_cantidad', textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                        ),
                        _BotonCantidad(
                          icono: Icons.add,
                          onTap: _cantidad < _maximoTanques ? () => setState(() => _cantidad++) : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var n = 1; n <= _maximoTanques; n++) ...[
                          Expanded(
                            child: _Chip(
                              texto: '$n',
                              seleccionado: _cantidad == n,
                              onTap: () => setState(() => _cantidad = n),
                            ),
                          ),
                          if (n < _maximoTanques) const SizedBox(width: 8),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(child: Text('Precio oficial por tanque', style: TextStyle(color: VendedorTema.mutado))),
                        Text(precio == null ? '—' : formatoDolares(precio),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Tarjeta(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PasoTitulo(numero: 3, titulo: 'Forma de pago'),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Efectivo', label: Text('Efectivo')),
                        ButtonSegment(value: 'Transferencia', label: Text('Transferencia')),
                      ],
                      selected: {_formaPago},
                      onSelectionChanged: (seleccion) => setState(() => _formaPago = seleccion.first),
                    ),
                    if (_formaPago == 'Transferencia') ...[
                      const SizedBox(height: 14),
                      if (configuracion.value != null) _CuentaBox(cuenta: configuracion.value!.cuenta),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _elegirFoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(_fotoBytes == null ? 'Tomar o elegir foto del comprobante' : 'Cambiar foto'),
                      ),
                      if (_fotoBytes != null) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(_fotoBytes!, height: 200, fit: BoxFit.contain),
                        ),
                      ],
                      const SizedBox(height: 8),
                      const Text('La foto no garantiza que el dinero llegó: confírmelo en la cuenta.',
                          style: TextStyle(color: VendedorTema.mutado, fontSize: 12)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text('Nombre, dirección y firma se llenan a mano en la hoja impresa.',
                  style: TextStyle(color: VendedorTema.mutado, fontSize: 12)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: VendedorTema.error)),
              ],
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: VendedorTema.linea)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (motivo != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(motivo, style: const TextStyle(color: VendedorTema.mutado, fontSize: 12)),
                ),
              Row(
                children: [
                  const Text('Total', style: TextStyle(color: VendedorTema.mutado)),
                  const SizedBox(width: 10),
                  Text(total == null ? '—' : formatoDolares(total),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: FilledButton(
                      onPressed: (motivo == null && !_guardando) ? () => _guardar(configuracion.value!, posicion) : null,
                      child: _guardando
                          ? const SizedBox(height: 18, width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Guardar venta'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Pantalla después de guardar: la fila que debe escribir en la hoja impresa.
  Widget _resultado(_Registro registro) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Tarjeta(
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(color: Color(0xFFE5F4E9), shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 44, color: VendedorTema.ok),
              ),
              const SizedBox(height: 12),
              const Text('Venta registrada', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text('Hoja ${registro.hoja} · fila ${registro.fila}',
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: VendedorTema.rojo)),
              const SizedBox(height: 8),
              const Text('Escriba en esa fila de la hoja impresa:', style: TextStyle(color: VendedorTema.mutado)),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBE3),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFB99D00), width: 2),
                ),
                child: Column(
                  children: [
                    _Linea(etiqueta: 'Cédula', valor: registro.cedula),
                    _Linea(etiqueta: 'Tanques', valor: '${registro.cantidad}'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text('Complete a mano: nombres y apellidos, dirección y firma.',
                  textAlign: TextAlign.center, style: TextStyle(color: VendedorTema.mutado, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: _nueva, child: const Text('Registrar otra venta')),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () {
            _nueva();
            widget.alVolverInicio();
          },
          child: const Text('Volver al inicio'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: VendedorTema.error, side: const BorderSide(color: VendedorTema.error, width: 2)),
          onPressed: _anulando ? null : _anular,
          child: _anulando
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Anular esta venta'),
        ),
      ],
    );
  }
}

class _BotonCantidad extends StatelessWidget {
  const _BotonCantidad({required this.icono, required this.onTap});

  final IconData icono;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          side: const BorderSide(color: VendedorTema.borde, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onTap,
        child: Icon(icono, color: onTap == null ? VendedorTema.borde : VendedorTema.tinta),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.texto, required this.seleccionado, required this.onTap});

  final String texto;
  final bool seleccionado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: seleccionado ? VendedorTema.tinta : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: seleccionado ? VendedorTema.tinta : VendedorTema.linea, width: 1.5),
        ),
        child: Text(texto,
            style: TextStyle(
                fontSize: 17,
                fontWeight: seleccionado ? FontWeight.w700 : FontWeight.w400,
                color: seleccionado ? Colors.white : VendedorTema.tinta)),
      ),
    );
  }
}

class _CuentaBox extends StatelessWidget {
  const _CuentaBox({required this.cuenta});

  final CuentaBancaria cuenta;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: VendedorTema.tinta, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Text('Transfiera a ${cuenta.banco} · ${cuenta.tipo}',
              style: const TextStyle(color: Color(0xFFD8D7DC), fontSize: 13)),
          const SizedBox(height: 4),
          Text(cuenta.numero,
              style: const TextStyle(color: VendedorTema.amarillo, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 3)),
          Text(cuenta.titular, style: const TextStyle(color: Colors.white, fontSize: 13)),
        ],
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta)),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ],
      ),
    );
  }
}
