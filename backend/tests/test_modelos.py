import tempfile
import unittest
from datetime import date
from pathlib import Path

from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from flask_migrate import downgrade, upgrade
from sqlalchemy import inspect, select
from sqlalchemy.exc import IntegrityError

from app import crear_app
from app.config import url_de_postgres
from app.extensiones import db
from app.models import Comprobante, Precio, Usuario, Venta


class ConBaseMigrada(unittest.TestCase):
    """Cada prueba usa una base nueva creada con las migraciones, como en producción."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        url = "sqlite:///" + (Path(self.tmp.name) / "prueba.sqlite3").as_posix()
        self.app = crear_app("pruebas", {"SQLALCHEMY_DATABASE_URI": url})
        self.contexto = self.app.app_context()
        self.contexto.push()
        upgrade()

    def tearDown(self):
        db.session.remove()
        db.engine.dispose()
        self.contexto.pop()
        self.tmp.cleanup()


class Migraciones(ConBaseMigrada):
    def test_coinciden_con_los_modelos(self):
        with db.engine.connect() as conexion:
            self.assertEqual(compare_metadata(MigrationContext.configure(conexion), db.metadata), [])

    def test_precio_inicial(self):
        self.assertEqual(db.session.scalars(select(Precio.centavos)).all(), [165])

    def test_se_pueden_revertir(self):
        downgrade(revision="base")
        self.assertEqual(inspect(db.engine).get_table_names(), ["alembic_version"])
        upgrade()
        self.assertIn("venta", inspect(db.engine).get_table_names())


class Restricciones(ConBaseMigrada):
    def setUp(self):
        super().setUp()
        self.vendedor = Usuario(usuario="carlos", nombre="Carlos Pérez", rol="vendedor", clave_hash="x")
        db.session.add(self.vendedor)
        db.session.commit()

    def venta(self, **cambios):
        datos = dict(id="venta-0001", vendedor_id=self.vendedor.id, fecha=date(2026, 12, 8), hoja=1, nro=1,
                     cedula="1712345675", cantidad=2, precio_centavos=165, total_centavos=330,
                     forma_pago="Efectivo")
        datos.update(cambios)
        return Venta(**datos)

    def rechaza(self, objeto):
        db.session.add(objeto)
        with self.assertRaises(IntegrityError):
            db.session.commit()
        db.session.rollback()

    def test_venta_correcta(self):
        db.session.add(self.venta())
        db.session.commit()
        guardada = db.session.get(Venta, "venta-0001")
        self.assertFalse(guardada.anulada)
        self.assertNotIn("1712345675", repr(guardada))

    def test_reglas_del_negocio(self):
        for cambios in ({"cantidad": 5, "total_centavos": 825}, {"cantidad": 0, "total_centavos": 0},
                        {"nro": 21}, {"hoja": 0}, {"total_centavos": 100}, {"forma_pago": "Cheque"}):
            with self.subTest(cambios=cambios):
                self.rechaza(self.venta(**cambios))

    def test_no_se_repite_una_fila(self):
        db.session.add(self.venta())
        db.session.commit()
        self.rechaza(self.venta(id="venta-0002"))

    def test_vendedor_debe_existir(self):
        self.rechaza(self.venta(vendedor_id=999))

    def test_usuario_unico_y_rol_valido(self):
        self.rechaza(Usuario(usuario="carlos", nombre="Otro", rol="vendedor", clave_hash="x"))
        self.rechaza(Usuario(usuario="ana", nombre="Ana", rol="jefe", clave_hash="x"))

    def test_comprobante_debe_estar_en_algun_lugar(self):
        db.session.add(self.venta())
        db.session.commit()
        self.rechaza(Comprobante(venta_id="venta-0001"))
        db.session.add(Comprobante(venta_id="venta-0001", contenido=b"foto"))
        db.session.commit()


class DireccionDeBase(unittest.TestCase):
    def test_exige_cifrado_en_postgres(self):
        self.assertEqual(url_de_postgres("postgres://u:c@host:5432/postgres"),
                         "postgresql+psycopg://u:c@host:5432/postgres?sslmode=require")
        self.assertTrue(url_de_postgres("postgresql://h/db?a=1").endswith("?a=1&sslmode=require"))


if __name__ == "__main__":
    unittest.main()
