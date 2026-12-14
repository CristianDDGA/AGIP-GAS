import 'package:flutter/material.dart';

/// Colores y piezas visuales del panel del administrador (tomados del CSS del prototipo).
class AdminTema {
  static const lateral = Color(0xFF18181B);
  static const lateralSub = Color(0xFF2E3244);
  static const lateralBorde = Color(0xFF334155);
  static const inactivo = Color(0xFF94A3B8);
  static const rojo = Color(0xFFBE123C);
  static const amarillo = Color(0xFFFACC15);
  static const amarilloFuerte = Color(0xFFEAB308);
  static const tinta = Color(0xFF18181B);
  static const mutado = Color(0xFF52525B);
  static const error = Color(0xFFB91C1C);
  static const borde = Color(0xFFE5E7EB);
  static const fondo = Color(0xFFFAFAFA);
  static const encabezado = Color(0xFFF4F4F5);
  static const contorno = Color(0xFFA1A1AA);

  /// Tema del panel: botones y campos con radio de 8 px, diálogos con radio de 12 px.
  static ThemeData tema(ThemeData base) {
    final radio8 = BorderRadius.circular(8);
    return base.copyWith(
      scaffoldBackgroundColor: fondo,
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        titleTextStyle: const TextStyle(color: tinta, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        labelStyle: const TextStyle(color: mutado, fontSize: 13),
        border: OutlineInputBorder(borderRadius: radio8, borderSide: const BorderSide(color: contorno)),
        enabledBorder: OutlineInputBorder(borderRadius: radio8, borderSide: const BorderSide(color: contorno)),
        focusedBorder: OutlineInputBorder(borderRadius: radio8, borderSide: const BorderSide(color: rojo, width: 2)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: botonPrincipal()),
      outlinedButtonTheme: OutlinedButtonThemeData(style: botonSecundario()),
    );
  }

  static BoxDecoration tarjeta() => BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borde),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      );

  static ButtonStyle botonPrincipal() => FilledButton.styleFrom(
        backgroundColor: rojo,
        foregroundColor: Colors.white,
        disabledBackgroundColor: rojo.withValues(alpha: 0.45),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      );

  static ButtonStyle botonSecundario() => OutlinedButton.styleFrom(
        foregroundColor: tinta,
        side: const BorderSide(color: contorno),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      );
}

/// Cuadrícula de indicadores estilo auto-fit del prototipo (mínimo 200 px por columna).
class CuadriculaKpi extends StatelessWidget {
  const CuadriculaKpi({super.key, required this.hijos});

  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, caja) {
      final columnas = (caja.maxWidth / 200).floor().clamp(1, 4);
      final ancho = (caja.maxWidth - 14 * (columnas - 1)) / columnas;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [for (final h in hijos) SizedBox(width: ancho, child: h)],
      );
    });
  }
}

/// "$657.55" a partir de centavos.
String dolares(int centavos) => '\$${(centavos / 100).toStringAsFixed(2)}';

/// "2026-12-11" a "11/12/2026".
String fechaCorta(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

/// DateTime a "2026-12-11" (formato de la API).
String fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

/// Indicador con la barra amarilla a la izquierda (el ancho lo pone la cuadrícula).
class KpiTarjeta extends StatelessWidget {
  const KpiTarjeta({super.key, required this.titulo, required this.valor});

  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: AdminTema.tarjeta(),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 5, color: AdminTema.amarilloFuerte),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo, style: const TextStyle(color: AdminTema.mutado, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(valor, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tabla con encabezado negro y filas separadas por línea, como en el prototipo.
class TablaAdmin extends StatelessWidget {
  const TablaAdmin({super.key, required this.encabezados, required this.filas});

  final List<String> encabezados;
  final List<List<Widget>> filas;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AdminTema.tarjeta(),
      clipBehavior: Clip.antiAlias,
      child: Table(
        border: const TableBorder(horizontalInside: BorderSide(color: AdminTema.borde)),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: AdminTema.tinta),
            children: [
              for (final e in encabezados)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                  child: Text(e, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          for (final fila in filas)
            TableRow(
              children: [
                for (final celda in fila)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9), child: celda),
              ],
            ),
        ],
      ),
    );
  }
}

/// Controles de página: "Anterior", "Página X de Y" y "Siguiente". Se oculta si cabe en una página.
class PaginadorAdmin extends StatelessWidget {
  const PaginadorAdmin({
    required this.total,
    required this.pagina,
    required this.porPagina,
    required this.onPagina,
  });

  final int total;
  final int pagina;
  final int porPagina;
  final ValueChanged<int> onPagina;

  @override
  Widget build(BuildContext context) {
    if (total <= porPagina) return const SizedBox.shrink();
    final paginas = (total / porPagina).ceil();
    final desde = pagina * porPagina + 1;
    final hasta = ((pagina + 1) * porPagina).clamp(0, total);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Text('Mostrando $desde a $hasta de $total', style: const TextStyle(color: AdminTema.mutado)),
          const Spacer(),
          OutlinedButton(
            onPressed: pagina > 0 ? () => onPagina(pagina - 1) : null,
            child: const Text('Anterior'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('Página ${pagina + 1} de $paginas'),
          ),
          OutlinedButton(
            onPressed: pagina < paginas - 1 ? () => onPagina(pagina + 1) : null,
            child: const Text('Siguiente'),
          ),
        ],
      ),
    );
  }
}
