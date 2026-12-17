import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../controllers/sesion_controller.dart';
import '../services/api_exception.dart';

const _amarillo = Color(0xFFFACC15);
const _amarilloOscuro = Color(0xFFEAB308);
const _amarilloSuave = Color(0xFFFEF9C3);
const _rojo = Color(0xFFBE123C);
const _gris = Color(0xFF2E3244);
const _grisTexto = Color(0xFF4B5263);
const _negro = Color(0xFF18181B);

/// Pantalla de ingreso. En la web entra el administrador; en el móvil, el vendedor.
class EntrarPage extends ConsumerStatefulWidget {
  const EntrarPage({super.key});

  @override
  ConsumerState<EntrarPage> createState() => _EntrarPageState();
}

class _EntrarPageState extends ConsumerState<EntrarPage> {
  final _usuario = TextEditingController();
  final _clave = TextEditingController();
  bool _enviando = false;
  bool _mostrarClave = false;
  String? _error;

  @override
  void dispose() {
    _usuario.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final usuario = _usuario.text.trim();
    final clave = _clave.text;
    if (usuario.isEmpty || clave.isEmpty) {
      setState(() => _error = 'Escribe tu usuario y tu clave.');
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await ref.read(sesionProvider.notifier).iniciar(usuario: usuario, clave: clave);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return kIsWeb ? _vistaWeb(context) : _vistaMovil(context);
  }

  // ---------- Móvil (vendedor) ----------

  Widget _vistaMovil(BuildContext context) {
    return Scaffold(
      backgroundColor: _amarillo,
      body: Stack(
        children: [
          Positioned(
            top: -70,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: const BoxDecoration(color: _amarilloOscuro, shape: BoxShape.circle),
            ),
          ),
          Positioned(
            left: -20,
            top: 230,
            child: Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(color: _rojo, shape: BoxShape.circle),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    children: [
                      _logoCirculo(size: 104, fondo: Colors.white),
                      const SizedBox(height: 28),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Hola, vendedor',
                              textAlign: TextAlign.center,
                              style: _poppins(22, FontWeight.w600, _negro),
                            ),
                            const SizedBox(height: 20),
                            _campo(
                              controlador: _usuario,
                              etiqueta: 'Usuario',
                              icono: Icons.person_outline,
                              siguiente: true,
                            ),
                            const SizedBox(height: 12),
                            _campo(
                              controlador: _clave,
                              etiqueta: 'Clave o PIN',
                              icono: Icons.lock_outline,
                              oculto: true,
                              teclado: TextInputType.number,
                              alEnviar: _entrar,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: _poppins(12, FontWeight.w400, const Color(0xFFA8001C)),
                              ),
                            ],
                            const SizedBox(height: 20),
                            _botonEntrar(),
                            const SizedBox(height: 14),
                            Text(
                              'Solo para vendedores registrados.',
                              textAlign: TextAlign.center,
                              style: _poppins(11, FontWeight.w400, _grisTexto),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Web (administrador) ----------

  Widget _vistaWeb(BuildContext context) {
    return Scaffold(
      backgroundColor: _gris,
      body: Stack(
        children: [
          Positioned(
            top: -60,
            right: -50,
            child: Container(
              width: 200,
              height: 200,
              decoration: const BoxDecoration(color: _amarillo, shape: BoxShape.circle),
            ),
          ),
          Positioned(
            left: -40,
            bottom: -50,
            child: Container(
              width: 160,
              height: 160,
              decoration: const BoxDecoration(color: _rojo, shape: BoxShape.circle),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(child: _panelMarca()),
                        Expanded(child: _panelFormulario()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panelMarca() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _logoCirculo(size: 64, fondo: _amarillo),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Panel del administrador', style: _poppins(24, FontWeight.w600, _gris)),
              const SizedBox(height: 8),
              Text(
                'Ventas, hojas de registro y precios del día.',
                style: _poppins(13, FontWeight.w400, _grisTexto),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _panelFormulario() {
    return Container(
      color: _amarilloSuave,
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Iniciar sesión', style: _poppins(20, FontWeight.w600, _gris)),
          const SizedBox(height: 20),
          _campo(
            controlador: _usuario,
            etiqueta: 'Usuario',
            icono: Icons.person_outline,
            siguiente: true,
          ),
          const SizedBox(height: 12),
          _campo(
            controlador: _clave,
            etiqueta: 'Clave',
            icono: Icons.lock_outline,
            oculto: !_mostrarClave,
            alEnviar: _entrar,
            sufijo: IconButton(
              icon: Icon(_mostrarClave ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _grisTexto),
              tooltip: _mostrarClave ? 'Ocultar clave' : 'Mostrar clave',
              onPressed: () => setState(() => _mostrarClave = !_mostrarClave),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: _poppins(12, FontWeight.w400, const Color(0xFFA8001C))),
          ],
          const SizedBox(height: 20),
          _botonEntrar(),
        ],
      ),
    );
  }

  // ---------- Piezas compartidas ----------

  Widget _logoCirculo({required double size, required Color fondo}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Image.asset('assets/logo_marca.png', width: size * 0.5, height: size * 0.5, fit: BoxFit.contain),
    );
  }

  Widget _campo({
    required TextEditingController controlador,
    required String etiqueta,
    required IconData icono,
    bool oculto = false,
    bool siguiente = false,
    TextInputType? teclado,
    VoidCallback? alEnviar,
    Widget? sufijo,
  }) {
    final borde = OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: const BorderSide(color: _negro),
    );
    return TextField(
      controller: controlador,
      obscureText: oculto,
      keyboardType: teclado,
      textInputAction: siguiente ? TextInputAction.next : TextInputAction.done,
      onSubmitted: alEnviar == null ? null : (_) => alEnviar(),
      style: _poppins(14, FontWeight.w400, _negro),
      decoration: InputDecoration(
        hintText: etiqueta,
        hintStyle: _poppins(14, FontWeight.w400, _grisTexto),
        prefixIcon: Icon(icono, color: _negro, size: 20),
        suffixIcon: sufijo,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        border: borde,
        enabledBorder: borde,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: _rojo, width: 2),
        ),
      ),
    );
  }

  Widget _botonEntrar() {
    return SizedBox(
      height: 50,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: _rojo,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          textStyle: _poppins(15, FontWeight.w500, Colors.white),
        ),
        onPressed: _enviando ? null : _entrar,
        child: _enviando
            ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('Entrar'),
      ),
    );
  }

  TextStyle _poppins(double size, FontWeight peso, Color color) {
    return GoogleFonts.poppins(fontSize: size, fontWeight: peso, color: color);
  }
}

