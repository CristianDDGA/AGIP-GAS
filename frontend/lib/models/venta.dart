/// Una venta tal como la devuelve `GET /api/ventas`.
class Venta {
  const Venta({
    required this.id,
    required this.fechaVenta,
    required this.vendedorId,
    required this.cedula,
    required this.hoja,
    required this.fila,
    required this.cantidad,
    required this.precioCentavos,
    required this.totalCentavos,
    required this.formaPago,
    required this.anulada,
    required this.requiereRevision,
  });

  final String id;
  final String fechaVenta;
  final int vendedorId;
  final String cedula;
  final int hoja;
  final int fila;
  final int cantidad;
  final int precioCentavos;
  final int totalCentavos;
  final String formaPago;
  final bool anulada;
  final bool requiereRevision;

  factory Venta.desdeJson(Map<String, dynamic> json) => Venta(
        id: json['id'] as String,
        fechaVenta: json['fecha_venta'] as String,
        vendedorId: json['vendedor_id'] as int,
        cedula: json['cedula'] as String,
        hoja: json['hoja'] as int,
        fila: json['fila'] as int,
        cantidad: json['cantidad'] as int,
        precioCentavos: json['precio_centavos'] as int,
        totalCentavos: json['total_centavos'] as int,
        formaPago: json['forma_pago'] as String,
        anulada: json['anulada'] as bool,
        requiereRevision: json['requiere_revision'] as bool,
      );
}
