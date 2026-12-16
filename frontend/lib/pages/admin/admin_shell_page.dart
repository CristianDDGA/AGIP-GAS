import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/sesion_controller.dart';
import '../../utils/admin_tema.dart';
import 'comprobantes_admin_page.dart';
import 'cuenta_admin_page.dart';
import 'precio_admin_page.dart';
import 'registros_admin_page.dart';
import 'vendedores_admin_page.dart';

enum Seccion { listado, comprobantes, precio, agregarVendedor, gestionarVendedores, cuenta }

class _Sub {
  const _Sub(this.titulo, this.seccion);
  final String titulo;
  final Seccion seccion;
}

class _Grupo {
  const _Grupo(this.titulo, this.icono, this.subs, {this.directa});
  final String titulo;
  final IconData icono;
  final List<_Sub> subs;
  final Seccion? directa;

  bool contiene(Seccion s) => directa == s || subs.any((x) => x.seccion == s);
  Seccion get primera => directa ?? subs.first.seccion;
}

const _grupos = [
  _Grupo('Registros e impresión', Icons.description_outlined, [
    _Sub('Listado de hojas', Seccion.listado),
    _Sub('Comprobantes de transferencia', Seccion.comprobantes),
  ]),
  _Grupo('Precio oficial', Icons.payments_outlined, [], directa: Seccion.precio),
  _Grupo('Vendedores', Icons.person_outline, [
    _Sub('Agregar vendedor', Seccion.agregarVendedor),
    _Sub('Gestionar vendedores', Seccion.gestionarVendedores),
  ]),
  _Grupo('Cuenta bancaria', Icons.account_balance_outlined, [], directa: Seccion.cuenta),
];

const _titulos = {
  Seccion.listado: 'Listado de hojas',
  Seccion.comprobantes: 'Comprobantes de transferencia',
  Seccion.precio: 'Precio oficial',
  Seccion.agregarVendedor: 'Agregar vendedor',
  Seccion.gestionarVendedores: 'Gestionar vendedores',
  Seccion.cuenta: 'Cuenta bancaria',
};

/// Panel del administrador con el mismo diseño del prototipo.
class AdminShellPage extends ConsumerStatefulWidget {
  const AdminShellPage({super.key});

  @override
  ConsumerState<AdminShellPage> createState() => _AdminShellPageState();
}

class _AdminShellPageState extends ConsumerState<AdminShellPage> {
  Seccion _seccion = Seccion.listado;

  Widget _contenido() => switch (_seccion) {
        Seccion.listado => const RegistrosAdminPage(),
        Seccion.comprobantes => const ComprobantesAdminPage(),
        Seccion.precio => const PrecioAdminPage(),
        Seccion.agregarVendedor => const AgregarVendedorPage(),
        Seccion.gestionarVendedores => const GestionarVendedoresPage(),
        Seccion.cuenta => const CuentaAdminPage(),
      };

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionProvider).value;
    return Scaffold(
      backgroundColor: AdminTema.fondo,
      body: Row(
        children: [
          SizedBox(
            width: 256,
            child: Material(
              color: AdminTema.lateral,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Logo(),
                    for (final g in _grupos) _ItemGrupo(
                      grupo: g,
                      seccionActiva: _seccion,
                      onSeccion: (s) => setState(() => _seccion = s),
                    ),
                    const Spacer(),
                    ListTile(
                      leading: const Icon(Icons.logout, color: AdminTema.inactivo),
                      title: const Text('Cerrar sesión', style: TextStyle(color: AdminTema.inactivo)),
                      onTap: () => ref.read(sesionProvider.notifier).cerrar(),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: AdminTema.encabezado,
                    border: Border(bottom: BorderSide(color: AdminTema.borde)),
                  ),
                  padding: const EdgeInsets.fromLTRB(32, 12, 32, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _Quien(nombre: sesion?.nombre ?? ''),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_titulos[_seccion]!,
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(padding: const EdgeInsets.fromLTRB(32, 24, 32, 24), child: _contenido()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 16, 14, 22),
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(12)),
        border: Border(bottom: BorderSide(color: AdminTema.amarillo, width: 4)),
      ),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image(image: AssetImage('assets/logo_marca.png'), height: 48),
            SizedBox(width: 9),
            Image(image: AssetImage('assets/logo_nombre.png'), height: 16),
          ],
        ),
      ),
    );
  }
}

class _Quien extends StatelessWidget {
  const _Quien({required this.nombre});
  final String nombre;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircleAvatar(
          radius: 15,
          backgroundColor: AdminTema.rojo,
          child: Icon(Icons.person, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Text(nombre, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _ItemGrupo extends StatelessWidget {
  const _ItemGrupo({required this.grupo, required this.seccionActiva, required this.onSeccion});

  final _Grupo grupo;
  final Seccion seccionActiva;
  final ValueChanged<Seccion> onSeccion;

  @override
  Widget build(BuildContext context) {
    final activo = grupo.contiene(seccionActiva);
    final cabecera = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onSeccion(grupo.primera),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: activo ? AdminTema.rojo : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(grupo.icono, size: 20, color: activo ? Colors.white : AdminTema.inactivo),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                grupo.titulo,
                style: TextStyle(
                  color: activo ? Colors.white : AdminTema.inactivo,
                  fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 15,
                ),
              ),
            ),
            if (grupo.subs.isNotEmpty)
              Icon(activo ? Icons.expand_less : Icons.expand_more,
                  size: 18, color: activo ? Colors.white : AdminTema.inactivo),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Container(
        decoration: activo && grupo.subs.isNotEmpty
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 18))],
              )
            : null,
        child: Column(
          children: [
            cabecera,
            if (activo && grupo.subs.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AdminTema.lateralSub,
                  border: Border.all(color: AdminTema.lateralBorde),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                ),
                child: Column(
                  children: [
                    for (final sub in grupo.subs)
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => onSeccion(sub.seccion),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: sub.seccion == seccionActiva ? const Color(0x1AFFFFFF) : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: sub.seccion == seccionActiva ? AdminTema.amarillo : const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  sub.titulo,
                                  style: TextStyle(
                                    color: sub.seccion == seccionActiva ? Colors.white : const Color(0xFFCBD5E1),
                                    fontWeight: sub.seccion == seccionActiva ? FontWeight.w700 : FontWeight.w400,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
