"""Hojas diarias en Drive, con un Drive falso (sin red)."""
import unittest
from datetime import date

from services.drive_service import ClienteDrive
from services.reporte_drive_service import ReporteDriveService, nombre_archivo, nombre_mes
from utils.hoja_pdf import FilaHoja, HojaImpresa


class Respuesta:
    def __init__(self, datos=None):
        self._datos = datos or {}

    def raise_for_status(self):
        return None

    def json(self):
        return self._datos


class DriveFalso:
    """Guarda carpetas y archivos en memoria y registra cada llamada."""

    def __init__(self):
        self.carpetas = {}   # (nombre, padre) -> id
        self.archivos = {}   # (nombre, carpeta) -> id
        self.llamadas = []
        self._n = 0

    def _nuevo(self):
        self._n += 1
        return f"id{self._n}"

    def get(self, url, params=None, **kw):
        q = params["q"]
        self.llamadas.append(("GET", q))
        if "mimeType" in q:
            nombre = q.split("name = '")[1].split("'")[0]
            padre = q.split("'")[-2] if " in parents" in q else "root"
            return Respuesta({"files": [{"id": self.carpetas[(nombre, padre)]}]} if (nombre, padre) in self.carpetas else {"files": []})
        nombre = q.split("name = '")[1].split("'")[0]
        carpeta = q.split("'")[-2]
        existe = (nombre, carpeta) in self.archivos
        return Respuesta({"files": [{"id": self.archivos[(nombre, carpeta)]}] if existe else []})

    def post(self, url, json=None, params=None, data=None, headers=None, **kw):
        if json is not None:  # crear carpeta
            padre = json.get("parents", ["root"])[0]
            nuevo = self._nuevo()
            self.carpetas[(json["name"], padre)] = nuevo
            self.llamadas.append(("CARPETA", json["name"], padre))
            return Respuesta({"id": nuevo})
        nombre = data.decode("utf-8", "ignore").split('"name": "')[1].split('"')[0]
        carpeta = data.decode("utf-8", "ignore").split('"parents": ["')[1].split('"')[0]
        nuevo = self._nuevo()
        self.archivos[(nombre, carpeta)] = nuevo
        self.llamadas.append(("SUBIR", nombre, carpeta))
        return Respuesta({"id": nuevo})

    def patch(self, url, params=None, data=None, headers=None, **kw):
        self.llamadas.append(("REEMPLAZAR", url.rsplit("/", 1)[-1]))
        return Respuesta({"id": url.rsplit("/", 1)[-1]})


class Reportes:
    def __init__(self, hojas):
        self._hojas = hojas

    def hojas(self, desde, hasta):
        return self._hojas


def hoja(numero=18005):
    return HojaImpresa(date(2026, 12, 13), "Ana", numero, [FilaHoja(1, "1550007999", 1, 165)])


class NombresTests(unittest.TestCase):
    def test_carpeta_de_mes_y_nombre_de_archivo(self):
        self.assertEqual(nombre_mes(date(2026, 12, 13)), "12-diciembre")
        self.assertEqual(nombre_mes(date(2026, 1, 5)), "01-enero")
        self.assertEqual(nombre_archivo(date(2026, 12, 13)), "2026-12-13_hojas.pdf")


class SubidaDiaria(unittest.TestCase):
    def test_crea_raiz_anio_y_mes_anidados(self):
        drive = DriveFalso()
        resultado = ReporteDriveService(None, ClienteDrive(drive), Reportes([hoja()])).subir_dia(date(2026, 12, 13))
        self.assertEqual(resultado["estado"], "subido")
        carpetas = [(l[1], l[2]) for l in drive.llamadas if l[0] == "CARPETA"]
        self.assertEqual(carpetas, [("AGIP-GAS Reportes", "root"), ("2026", "id1"), ("12-diciembre", "id2")])
        self.assertEqual([l[1] for l in drive.llamadas if l[0] == "SUBIR"],
                         ["2026-12-13_hojas.pdf", "2026-12-13_hojas.xlsx"])

    def test_si_el_archivo_existe_se_reemplaza(self):
        drive = DriveFalso()
        servicio = ReporteDriveService(None, ClienteDrive(drive), Reportes([hoja()]))
        servicio.subir_dia(date(2026, 12, 13))
        drive.llamadas.clear()
        servicio.subir_dia(date(2026, 12, 13))
        self.assertEqual([l[0] for l in drive.llamadas if l[0] in ("SUBIR", "REEMPLAZAR")], ["REEMPLAZAR", "REEMPLAZAR"])

    def test_dia_sin_ventas_no_crea_nada(self):
        drive = DriveFalso()
        resultado = ReporteDriveService(None, ClienteDrive(drive), Reportes([])).subir_dia(date(2026, 12, 13))
        self.assertEqual(resultado["estado"], "sin_ventas")
        self.assertEqual(drive.llamadas, [])

    def test_rango_de_mas_de_31_dias_se_rechaza(self):
        with self.assertRaises(ValueError):
            ReporteDriveService(None, ClienteDrive(DriveFalso()), Reportes([])).subir_rango(
                date(2026, 1, 1), date(2026, 3, 1))


if __name__ == "__main__":
    unittest.main()
