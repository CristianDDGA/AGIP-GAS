import re
import unittest
from pathlib import Path

from config import ConfigurationError, Settings, url_de_postgres
from utils import limites
from utils.limitador import Limitador
from utils.seguridad import generar_token, hash_clave, huella_token, verificar_clave
from utils.validaciones import clave_admin_valida, usuario_valido
from utils.excepciones import ErrorNegocio

RAIZ = Path(__file__).resolve().parent.parent


class Configuracion(unittest.TestCase):
    def test_falta_database_url(self):
        with self.assertRaises(ConfigurationError):
            Settings.from_env({}, leer_archivo=False)

    def test_database_url_se_adapta_y_exige_cifrado(self):
        s = Settings.from_env({"DATABASE_URL": "postgres://u:p@h:5432/postgres"}, leer_archivo=False)
        self.assertEqual(s.database_url, "postgresql://u:p@h:5432/postgres?sslmode=require")
        self.assertEqual(url_de_postgres("postgresql://a?x=1"), "postgresql://a?x=1&sslmode=require")

    def test_cors_sin_comodin_y_puerto_por_defecto(self):
        s = Settings.from_env({"DATABASE_URL": "postgresql://a", "CORS_ORIGINS": "https://a.ejemplo, https://b.ejemplo"},
                              leer_archivo=False)
        self.assertEqual(s.cors_origins, ("https://a.ejemplo", "https://b.ejemplo"))
        self.assertEqual(s.port, 5000)
        with self.assertRaises(ConfigurationError):
            Settings.from_env({"DATABASE_URL": "postgresql://a", "CORS_ORIGINS": "*"}, leer_archivo=False)


class Seguridad(unittest.TestCase):
    def test_clave_se_verifica_y_no_se_guarda_en_claro(self):
        resumen = hash_clave("clave-secreta-1")
        self.assertNotIn("clave-secreta-1", resumen)
        self.assertTrue(verificar_clave(resumen, "clave-secreta-1"))
        self.assertFalse(verificar_clave(resumen, "otra"))

    def test_token_y_huella(self):
        t = generar_token()
        self.assertNotEqual(t, generar_token())
        self.assertEqual(len(huella_token(t)), 64)
        self.assertNotIn(t, huella_token(t))


class Limitador_(unittest.TestCase):
    def test_bloquea_al_superar_el_maximo_y_se_libera_al_pasar_la_ventana(self):
        reloj = [0.0]
        limitador = Limitador(2, 60, reloj=lambda: reloj[0])
        self.assertTrue(limitador.permitir("ip"))
        self.assertTrue(limitador.permitir("ip"))
        self.assertFalse(limitador.permitir("ip"))
        self.assertTrue(limitador.permitir("otra-ip"))
        reloj[0] = 61
        self.assertTrue(limitador.permitir("ip"))


class Validaciones(unittest.TestCase):
    def test_usuario(self):
        self.assertEqual(usuario_valido("vendedor_1"), "vendedor_1")
        for malo in ("ab", "Admin", "con espacio", "x" * 21, "drop;--"):
            with self.assertRaises(ErrorNegocio):
                usuario_valido(malo)

    def test_clave_admin_y_caracteres_de_control(self):
        with self.assertRaises(ErrorNegocio):
            clave_admin_valida("corta")
        with self.assertRaises(ErrorNegocio):
            clave_admin_valida("una\nclave-larga")


class Limites(unittest.TestCase):
    def test_coinciden_con_el_esquema_sql(self):
        sql = (RAIZ / "database" / "schema.sql").read_text(encoding="utf-8")
        self.assertEqual(int(re.search(r"usuario\s+VARCHAR\((\d+)\)", sql).group(1)), limites.LARGO_USUARIO_MAX)
        self.assertEqual(int(re.search(r"nombre\s+VARCHAR\((\d+)\)", sql).group(1)), limites.LARGO_NOMBRE_MAX)
        self.assertEqual(int(re.search(r"detalle\s+VARCHAR\((\d+)\)", sql).group(1)), 200)


if __name__ == "__main__":
    unittest.main()
