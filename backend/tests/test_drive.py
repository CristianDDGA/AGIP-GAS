"""Drive y comprobantes con un Drive falso: sin red."""
import unittest
from datetime import date

from services.comprobante_service import ComprobanteService
from services.drive_service import ClienteDrive
from tests.fakes import BaseDatosFalsa

ID = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
FOTO = b"\xff\xd8\xff" + b"foto"


class Respuesta:
    def __init__(self, datos=None, error=False):
        self._datos = datos or {}
        self._error = error

    def raise_for_status(self):
        if self._error:
            raise RuntimeError("fallo de red")

    def json(self):
        return self._datos


class SesionFalsa:
    """Imita la sesión autorizada de Google: registra cada llamada y responde a medida."""

    def __init__(self, carpeta_existe=True, falla_subida=False):
        self.llamadas = []
        self.carpeta_existe = carpeta_existe
        self.falla_subida = falla_subida

    def get(self, url, **kw):
        self.llamadas.append(("GET", url, kw))
        return Respuesta({"files": [{"id": "carpeta-1"}] if self.carpeta_existe else []})

    def post(self, url, **kw):
        self.llamadas.append(("POST", url, kw))
        if "upload" in url:
            return Respuesta({"id": "drive-99"}, error=self.falla_subida)
        return Respuesta({"id": "carpeta-nueva"})


class ClienteDriveTests(unittest.TestCase):
    def test_usa_la_carpeta_existente(self):
        sesion = SesionFalsa(carpeta_existe=True)
        self.assertEqual(ClienteDrive(sesion).carpeta(), "carpeta-1")
        self.assertFalse(any(m == "POST" for m, _, _ in sesion.llamadas))

    def test_crea_la_carpeta_si_no_existe(self):
        sesion = SesionFalsa(carpeta_existe=False)
        self.assertEqual(ClienteDrive(sesion).carpeta(), "carpeta-nueva")

    def test_subida_multipart_con_nombre_y_carpeta(self):
        sesion = SesionFalsa()
        drive_id = ClienteDrive(sesion).subir("comprobante_x.jpg", FOTO)
        self.assertEqual(drive_id, "drive-99")
        _, url, kw = sesion.llamadas[-1]
        self.assertIn("uploadType", kw["params"])
        self.assertIn(b'"parents": ["carpeta-1"]', kw["data"])
        self.assertIn(FOTO, kw["data"])
        self.assertTrue(kw["headers"]["Content-Type"].startswith("multipart/related; boundary="))


class ComprobanteTests(unittest.TestCase):
    def _fila(self, estado="pendiente", contenido=FOTO):
        return {"fecha_venta": date(2026, 12, 13), "contenido": contenido, "estado": estado}

    def test_sin_drive_queda_pendiente_sin_tocar_la_base(self):
        self.assertEqual(ComprobanteService(BaseDatosFalsa(), None).subir(ID), "sin_drive")

    def test_subida_correcta_vacia_la_foto_de_la_base(self):
        db = BaseDatosFalsa([self._fila()])
        servicio = ComprobanteService(db, ClienteDrive(SesionFalsa()))
        self.assertEqual(servicio.subir(ID), "subido")
        sql, params = db.cursor.consultas[-1]
        self.assertIn("contenido = NULL", sql)
        self.assertEqual(params, ("drive-99", ID))

    def test_si_drive_falla_la_foto_sigue_pendiente(self):
        db = BaseDatosFalsa([self._fila()])
        servicio = ComprobanteService(db, ClienteDrive(SesionFalsa(falla_subida=True)))
        self.assertEqual(servicio.subir(ID), "pendiente")
        self.assertFalse(any("UPDATE" in s for s, _ in db.cursor.consultas))

    def test_ya_subida_no_se_vuelve_a_subir(self):
        db = BaseDatosFalsa([self._fila(estado="subido", contenido=None)])
        self.assertEqual(ComprobanteService(db, ClienteDrive(SesionFalsa())).subir(ID), "ya_subido")


if __name__ == "__main__":
    unittest.main()
