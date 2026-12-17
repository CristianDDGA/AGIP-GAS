import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../services/admin_service.dart';
import '../../services/api_exception.dart';
import '../../utils/admin_tema.dart';
import '../../widgets/aviso.dart';
import '../../utils/entrada.dart';

/// Formulario "Agregar vendedor" (la API exige PIN de 6 dígitos).
class AgregarVendedorPage extends ConsumerStatefulWidget {
  const AgregarVendedorPage({super.key});

  @override
  ConsumerState<AgregarVendedorPage> createState() => _AgregarVendedorPageState();
}

class _AgregarVendedorPageState extends ConsumerState<AgregarVendedorPage> {
  final _nombre = TextEditingController();
  final _usuario = TextEditingController();
  final _pin = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _usuario.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _limpiar() {
    _nombre.clear();
    _usuario.clear();
    _pin.clear();
    setState(() {
      _error = null;
    });
  }

  Future<void> _crear() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      await ref.read(adminServiceProvider).crearVendedor(
            token,
            usuario: _usuario.text.trim(),
            nombre: _nombre.text.trim(),
            pin: _pin.text.trim(),
          );
      ref.invalidate(vendedoresAdminProvider);
      final nombre = _nombre.text.trim();
      _limpiar();
      if (mounted) avisarExito(context, 'Vendedor creado', 'Vendedor $nombre creado. Ya puede entrar a la app del teléfono con su usuario y PIN.');
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _fila(String etiqueta, Widget campo, {bool requerido = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 200,
            child: Text.rich(
              TextSpan(
                text: etiqueta,
                style: const TextStyle(fontSize: 14),
                children: [if (requerido) const TextSpan(text: ' *', style: TextStyle(color: AdminTema.error))],
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(width: 340, child: campo),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: AdminTema.tarjeta(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fila('Nombre completo', TextField(controller: _nombre, inputFormatters: [filtroNombre, LengthLimitingTextInputFormatter(60)], decoration: const InputDecoration(isDense: true))),
              _fila('Usuario', TextField(controller: _usuario, inputFormatters: [filtroUsuario, LengthLimitingTextInputFormatter(20)], decoration: const InputDecoration(isDense: true))),
              _fila(
                'PIN de 6 dígitos',
                TextField(
                  controller: _pin,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [filtroDigitos, LengthLimitingTextInputFormatter(6)],
                  maxLength: 6,
                  decoration: const InputDecoration(isDense: true, counterText: ''),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 216),
                child: Text(
                  'Los campos con * son obligatorios. El vendedor entra en la app del teléfono con este usuario y PIN.',
                  style: const TextStyle(color: AdminTema.mutado, fontSize: 13),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(left: 216),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton(
                      style: AdminTema.botonPrincipal(),
                      onPressed: _guardando ? null : _crear,
                      child: _guardando
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Crear vendedor'),
                    ),
                    OutlinedButton(
                      style: AdminTema.botonSecundario(),
                      onPressed: _guardando ? null : _limpiar,
                      child: const Text('Limpiar'),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 216),
                  child: Text(_error!, style: const TextStyle(color: AdminTema.error)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Tabla "Gestionar vendedores": activar o desactivar y cerrar sesión en sus teléfonos.
class GestionarVendedoresPage extends ConsumerWidget {
  const GestionarVendedoresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(vendedoresAdminProvider);
    return lista.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text(e.toString()),
      data: (vendedores) => ListView(
        children: [
          TablaAdmin(
            encabezados: const ['Nombre', 'Usuario', 'Estado', ''],
            filas: [
              for (final v in vendedores)
                [
                  Text(v.nombre),
                  Text(v.usuario),
                  Text(v.activo ? 'Activo' : 'Desactivado',
                      style: TextStyle(color: v.activo ? AdminTema.tinta : AdminTema.error)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      style: AdminTema.botonSecundario(),
                      onPressed: () => _editar(context, ref, v),
                      child: const Text('Editar'),
                    ),
                  ),
                ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editar(BuildContext context, WidgetRef ref, VendedorResumen v) async {
    await showDialog<void>(
      context: context,
      builder: (contexto) => _DialogoEditar(vendedor: v),
    );
  }
}

class _DialogoEditar extends ConsumerStatefulWidget {
  const _DialogoEditar({required this.vendedor});
  final VendedorResumen vendedor;

  @override
  ConsumerState<_DialogoEditar> createState() => _DialogoEditarState();
}

class _DialogoEditarState extends ConsumerState<_DialogoEditar> {
  late bool _activo = widget.vendedor.activo;
  late final TextEditingController _nombre = TextEditingController(text: widget.vendedor.nombre);
  final TextEditingController _pin = TextEditingController();

  @override
  void dispose() {
    _nombre.dispose();
    _pin.dispose();
    super.dispose();
  }

  bool get _sinCambios => _activo == widget.vendedor.activo && _nombre.text.trim() == widget.vendedor.nombre;
  bool _ocupado = false;
  String? _error;

  Future<void> _guardarEstado() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      final servicio = ref.read(adminServiceProvider);
      final nombre = _nombre.text.trim();
      if (nombre != widget.vendedor.nombre) {
        await servicio.renombrarVendedor(token, widget.vendedor.id, nombre);
      }
      if (_activo != widget.vendedor.activo) {
        await servicio.cambiarEstadoVendedor(token, widget.vendedor.id, _activo);
      }
      ref.invalidate(vendedoresAdminProvider);
      if (mounted) avisarExito(context, 'Cambios guardados', 'Los datos del vendedor se actualizaron.');
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cambiarPin() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      final n = await ref.read(adminServiceProvider).cambiarPin(token, widget.vendedor.id, _pin.text.trim());
      _pin.clear();
      if (mounted) {
        avisarExito(
          context,
          'PIN cambiado',
          'Entrégale el PIN nuevo a ${widget.vendedor.nombre}. Se cerraron $n sesión(es) anteriores en sus teléfonos.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cerrarTelefonos() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      final n = await ref.read(adminServiceProvider).revocarTelefonos(token, widget.vendedor.id);
      if (mounted) avisarExito(context, 'Sesiones cerradas', 'Se cerraron $n teléfonos de ${widget.vendedor.nombre}.');
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.vendedor.nombre),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Usuario: ${widget.vendedor.usuario}', style: const TextStyle(color: AdminTema.mutado)),
          const SizedBox(height: 12),
          TextField(
            controller: _nombre,
            inputFormatters: [filtroNombre, LengthLimitingTextInputFormatter(60)],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Nombre completo'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vendedor activo'),
            value: _activo,
            onChanged: _ocupado ? null : (v) => setState(() => _activo = v),
          ),
          const SizedBox(height: 12),
          const Text('Cambiar PIN', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          SizedBox(
            width: 340,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pin,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    inputFormatters: [filtroDigitos, LengthLimitingTextInputFormatter(6)],
                    maxLength: 6,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'PIN nuevo de 6 dígitos'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: AdminTema.botonSecundario(),
                  onPressed: _ocupado || _pin.text.trim().length != 6 ? null : _cambiarPin,
                  child: const Text('Cambiar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: AdminTema.botonSecundario(),
            onPressed: _ocupado ? null : _cerrarTelefonos,
            child: const Text('Cerrar sesión en sus teléfonos'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AdminTema.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        FilledButton(
          style: AdminTema.botonPrincipal(),
          onPressed: _ocupado || _sinCambios ? null : _guardarEstado,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
