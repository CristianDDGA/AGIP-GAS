import 'package:flutter/material.dart';

/// Colores y formas de la app del vendedor (tomados del prototipo del móvil).
class VendedorTema {
  static const rojo = Color(0xFFC0183F);
  static const rojoOscuro = Color(0xFF8F0F2E);
  static const amarillo = Color(0xFFF8D818);
  static const tinta = Color(0xFF17171A);
  static const mutado = Color(0xFF55565E);
  static const linea = Color(0xFFE4E2E6);
  static const fondo = Color(0xFFF6F5F7);
  static const ok = Color(0xFF17692C);
  static const error = Color(0xFFA8001C);
  static const borde = Color(0xFFB9B6BD);

  static ThemeData tema() {
    final base = ColorScheme.fromSeed(seedColor: rojo);
    return ThemeData(
      useMaterial3: true,
      colorScheme: base.copyWith(primary: rojo, surface: Colors.white),
      scaffoldBackgroundColor: fondo,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: tinta,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: linea)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: rojo,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: rojoOscuro,
          side: const BorderSide(color: Color(0xFFD9C4CA), width: 2),
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: borde, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: rojo, width: 2)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: amarillo,
        labelTextStyle: WidgetStateProperty.resolveWith((estados) => TextStyle(
              fontSize: 12,
              fontWeight: estados.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: estados.contains(WidgetState.selected) ? tinta : mutado,
            )),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

/// Tarjeta blanca con borde, como en el prototipo.
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VendedorTema.linea),
      ),
      child: child,
    );
  }
}

/// Paso numerado de una tarjeta de venta (círculo amarillo, como en el prototipo).
class PasoTitulo extends StatelessWidget {
  const PasoTitulo({super.key, required this.numero, required this.titulo});

  final int numero;
  final String titulo;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: VendedorTema.amarillo, shape: BoxShape.circle),
          child: Text('$numero', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ),
        const SizedBox(width: 10),
        Text(titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
