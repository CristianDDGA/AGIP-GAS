/// Sesión del usuario: el token que devuelve la API y el rol que trae.
class Sesion {
  const Sesion({required this.token, required this.rol, required this.nombre});

  final String token;
  final String rol;
  final String nombre;

  bool get esAdmin => rol == 'admin';
  bool get esVendedor => rol == 'vendedor';

  @override
  String toString() => 'Sesion($rol)'; // sin el token en los registros
}
