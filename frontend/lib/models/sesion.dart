/// Sesión del usuario: el token que devuelve la API y el rol que trae.
class Sesion {
  const Sesion({required this.token, required this.rol, required this.nombre, this.usuario = ''});

  final String token;
  final String rol;
  final String nombre;
  final String usuario;

  bool get esAdmin => rol == 'admin';
  bool get esVendedor => rol == 'vendedor';

  @override
  String toString() => 'Sesion($rol)'; // sin el token en los registros
}
