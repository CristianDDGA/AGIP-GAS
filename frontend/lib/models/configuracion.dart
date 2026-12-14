/// Precio y cuenta para transferencias, tal como los devuelve `GET /api/configuracion`.
class CuentaBancaria {
  const CuentaBancaria({required this.banco, required this.tipo, required this.numero, required this.titular});

  final String banco;
  final String tipo;
  final String numero;
  final String titular;

  factory CuentaBancaria.desdeJson(Map<String, dynamic> json) => CuentaBancaria(
        banco: json['banco'] as String,
        tipo: json['tipo'] as String,
        numero: json['numero'] as String,
        titular: json['titular'] as String,
      );
}

class Configuracion {
  const Configuracion({required this.precioCentavos, required this.cuenta});

  final int? precioCentavos;
  final CuentaBancaria cuenta;

  factory Configuracion.desdeJson(Map<String, dynamic> json) => Configuracion(
        precioCentavos: json['precio_centavos'] as int?,
        cuenta: CuentaBancaria.desdeJson(json['cuenta'] as Map<String, dynamic>),
      );
}
