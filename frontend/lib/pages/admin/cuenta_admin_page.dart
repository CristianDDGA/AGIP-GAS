import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/admin_controller.dart';
import '../../controllers/sesion_controller.dart';
import '../../services/api_exception.dart';
import '../../utils/admin_tema.dart';
import '../../widgets/aviso.dart';
import '../../utils/entrada.dart';

const _tiposCuenta = ['Ahorros', 'Corriente'];

class CuentaAdminPage extends ConsumerStatefulWidget {
  const CuentaAdminPage({super.key});

  @override
  ConsumerState<CuentaAdminPage> createState() => _CuentaAdminPageState();
}

class _CuentaAdminPageState extends ConsumerState<CuentaAdminPage> {
  final _banco = TextEditingController();
  final _numero = TextEditingController();
  final _titular = TextEditingController();
  String _tipo = _tiposCuenta.first;
  bool _cargada = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _banco.dispose();
    _numero.dispose();
    _titular.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final banco = _banco.text.trim();
    final numero = _numero.text.trim();
    final titular = _titular.text.trim();
    if (banco.length < 2 || titular.length < 2) {
      setState(() => _error = 'Banco y titular deben tener al menos 2 letras.');
      return;
    }
    if (!RegExp(r'^[0-9]{6,30}$').hasMatch(numero)) {
      setState(() => _error = 'El número de cuenta debe tener de 6 a 30 dígitos.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final token = ref.read(sesionProvider).value!.token;
      await ref.read(adminServiceProvider).cambiarCuenta(
            token,
            banco: banco,
            tipo: _tipo,
            numero: numero,
            titular: titular,
          );
      ref.invalidate(cuentaAdminProvider);
      if (mounted) avisarExito(context, 'Cuenta guardada', 'Los vendedores la verán en su teléfono.');
    } on ApiException catch (error) {
      if (mounted) avisarError(context, error.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuenta = ref.watch(cuentaAdminProvider);
    cuenta.whenData((actual) {
      if (!_cargada && actual != null) {
        _cargada = true;
        _banco.text = actual.banco;
        _numero.text = actual.numero;
        _titular.text = actual.titular;
        _tipo = _tiposCuenta.contains(actual.tipo) ? actual.tipo : _tipo;
      }
    });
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
                  SizedBox(width: 220, child: TextField(controller: _banco, decoration: const InputDecoration(labelText: 'Banco'))),
                  SizedBox(
                    width: 150,
                    child: DropdownButtonFormField<String>(
                      initialValue: _tipo,
                      decoration: const InputDecoration(labelText: 'Tipo'),
                      items: [for (final t in _tiposCuenta) DropdownMenuItem(value: t, child: Text(t))],
                      onChanged: (v) => setState(() => _tipo = v ?? _tipo),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _numero,
                      keyboardType: TextInputType.number,
                      inputFormatters: [filtroDigitos, LengthLimitingTextInputFormatter(30)],
                      decoration: const InputDecoration(labelText: 'Número de cuenta'),
                    ),
                  ),
                  SizedBox(width: 260, child: TextField(controller: _titular, decoration: const InputDecoration(labelText: 'Titular'))),
                  FilledButton(
                    style: AdminTema.botonPrincipal(),
                    onPressed: _guardando ? null : _guardar,
                    child: _guardando
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Guardar cuenta'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Los vendedores ven esta cuenta en su teléfono. Sin internet, se actualiza cuando el teléfono se conecta.',
                style: TextStyle(color: AdminTema.mutado, fontSize: 13),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AdminTema.error)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
