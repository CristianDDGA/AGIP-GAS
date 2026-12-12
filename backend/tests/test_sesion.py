import unittest
from datetime import datetime, timedelta, timezone

from services.sesion_service import SesionService
from utils.excepciones import ErrorNegocio
from utils.seguridad import hash_clave
from tests.fakes import FakeAuditoria, FakeDispositivos, FakeUsuarios

AHORA = datetime(2026, 12, 11, 12, 0, tzinfo=timezone.utc)
CLAVE_ADMIN = "clave-admin-123"
PIN = "123456"


class Sesiones(unittest.TestCase):
    def setUp(self):
        self.reloj = [AHORA]
        self.usuarios, self.dispositivos, self.auditoria = FakeUsuarios(), FakeDispositivos(), FakeAuditoria()
        self.servicio = SesionService(self.usuarios, self.dispositivos, self.auditoria, ahora=lambda: self.reloj[0])
        self.admin = self.usuarios.crear("admin", "Administrador", "admin", hash_clave(CLAVE_ADMIN))
        self.vendedor = self.usuarios.crear("vendedor1", "Vendedor", "vendedor", hash_clave(PIN))

    def fallar(self, usuario, clave):
        with self.assertRaises(ErrorNegocio) as ctx:
            self.servicio.iniciar(usuario, clave, "Tel")
        return ctx.exception

    def test_inicio_devuelve_token_y_guarda_solo_la_huella(self):
        token, usuario = self.servicio.iniciar("admin", CLAVE_ADMIN, "PC")
        self.assertEqual(usuario.rol, "admin")
        guardado = self.dispositivos.filas[0]
        self.assertNotEqual(guardado.token_huella, token)
        self.assertNotIn(token, repr(self.dispositivos.filas))

    def test_credenciales_malas_responden_igual_y_no_revelan_la_cuenta(self):
        a = self.fallar("admin", "mala")
        b = self.fallar("nadie", "mala")
        self.assertEqual((a.estado, a.mensaje), (401, "Usuario o clave incorrectos"))
        self.assertEqual((b.estado, b.mensaje), (401, "Usuario o clave incorrectos"))

    def test_cinco_fallos_bloquean_y_el_plazo_vence(self):
        for _ in range(5):
            self.fallar("vendedor1", "000000")
        bloqueo = self.fallar("vendedor1", PIN)
        self.assertEqual(bloqueo.estado, 429)
        self.assertIn("15 minutos", bloqueo.mensaje)
        self.reloj[0] = AHORA + timedelta(minutes=15, seconds=1)
        token, _ = self.servicio.iniciar("vendedor1", PIN, "Tel")
        self.assertTrue(token)

    def test_acierto_reinicia_el_contador(self):
        for _ in range(4):
            self.fallar("vendedor1", "000000")
        self.servicio.iniciar("vendedor1", PIN, "Tel")
        for _ in range(4):
            self.fallar("vendedor1", "000000")
        self.assertIsNone(self.usuarios.buscar_por_nombre("vendedor1").bloqueado_hasta)

    def test_admin_caduca_a_las_ocho_horas_vendedor_no(self):
        t_admin, _ = self.servicio.iniciar("admin", CLAVE_ADMIN, "PC")
        t_vend, _ = self.servicio.iniciar("vendedor1", PIN, "Tel")
        self.reloj[0] = AHORA + timedelta(hours=7)
        self.assertTrue(self.servicio.validar(t_admin))
        self.reloj[0] = AHORA + timedelta(hours=8, seconds=1)
        with self.assertRaises(ErrorNegocio):
            self.servicio.validar(t_admin)
        self.reloj[0] = AHORA + timedelta(days=1000)
        self.assertTrue(self.servicio.validar(t_vend))

    def test_cerrar_revoca_solo_ese_dispositivo(self):
        t1, _ = self.servicio.iniciar("vendedor1", PIN, "Tel 1")
        t2, _ = self.servicio.iniciar("vendedor1", PIN, "Tel 2")
        _, d1 = self.servicio.validar(t1)
        self.servicio.cerrar(d1)
        with self.assertRaises(ErrorNegocio):
            self.servicio.validar(t1)
        self.assertTrue(self.servicio.validar(t2))

    def test_cuenta_desactivada_no_entra_ni_usa_tokens(self):
        token, _ = self.servicio.iniciar("vendedor1", PIN, "Tel")
        self.usuarios.desactivar(self.vendedor.id)
        with self.assertRaises(ErrorNegocio):
            self.servicio.validar(token)
        self.assertEqual(self.fallar("vendedor1", PIN).estado, 401)

    def test_crear_admin_valida_y_no_duplica(self):
        with self.assertRaises(ErrorNegocio):
            self.servicio.crear_admin("otro", "corta")
        with self.assertRaises(ErrorNegocio):
            self.servicio.crear_admin("admin", CLAVE_ADMIN)
        nuevo = self.servicio.crear_admin("jefe", "clave-larga-99")
        self.assertEqual(nuevo.rol, "admin")

    def test_auditoria_no_guarda_secretos(self):
        token, _ = self.servicio.iniciar("admin", CLAVE_ADMIN, "PC")
        self.fallar("admin", "mala-clave-xyz")
        texto = repr(self.auditoria.registros)
        for secreto in (token, CLAVE_ADMIN, "mala-clave-xyz"):
            self.assertNotIn(secreto, texto)
        acciones = {accion for _, accion, _ in self.auditoria.registros}
        self.assertTrue({"sesion.inicio", "sesion.fallo"} <= acciones)


if __name__ == "__main__":
    unittest.main()
