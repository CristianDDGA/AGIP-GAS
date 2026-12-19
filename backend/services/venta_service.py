"""Ventas: registro de compras del teléfono y anulaciones.

Reglas y cómo se protegen (todo en la base de datos, no en Python):
1. Máximo 4 tanques por cédula y día. Una sola sentencia INSERT ... ON CONFLICT ... WHERE suma el
   tanque solo si el total no pasa de 4. Dos teléfonos a la vez no pueden pasarse del límite.
2. Cada compra es un evento con `id` (UUID del teléfono). Si el teléfono reenvía la misma venta,
   el INSERT no hace nada y la transacción se deshace: no se suma dos veces.
3. Una fila de hoja solo puede ocuparla una cédula: la restricción UNIQUE lo garantiza.
4. Cada venta se guarda en UNA transacción: si algo falla, no queda nada a medias.
5. Orden de bloqueo fijo (primero el registro del día, después la venta): así no hay bloqueos cruzados.
6. Una lote de ventas se procesa venta por venta: una venta rechazada no impide guardar las demás.
"""
from __future__ import annotations

import hashlib
from datetime import timedelta

from psycopg.errors import UniqueViolation

from models.usuario import Usuario
from utils import limites as L
from utils import validaciones as v
from utils.excepciones import ErrorNegocio, ValidationError, datos_invalidos
from utils.reloj import hoy_ecuador

DIAS_HACIA_ATRAS = 7  # una venta del teléfono puede llegar con hasta una semana de retraso (sin internet)


class _Duplicada(Exception):
    """La venta ya estaba guardada: se deshace la transacción y se informa como duplicada."""


class VentaService:
    def __init__(self, db, precios, cuentas, auditoria):
        self._db = db
        self._precios = precios
        self._cuentas = cuentas
        self._auditoria = auditoria

    # ------------------------------------------------------------ registro

    def registrar_lote(self, vendedor: Usuario, dispositivo_id: int, ventas: list) -> list[dict]:
        if not 1 <= len(ventas) <= L.VENTAS_POR_LOTE:
            raise ValidationError(f"El lote debe tener entre 1 y {L.VENTAS_POR_LOTE} ventas.")
        return [self._registrar_una(vendedor, dispositivo_id, datos) for datos in ventas]

    def _registrar_una(self, vendedor: Usuario, dispositivo_id: int, datos) -> dict:
        identificador = datos.get("id") if isinstance(datos, dict) else None
        try:
            venta = validar_venta(datos)
            estado = self._guardar(vendedor, dispositivo_id, venta)
            return {"id": venta["id"], "estado": estado}
        except ValidationError as error:
            return {"id": identificador, "estado": "rechazada", "codigo": "datos_invalidos", "mensaje": str(error)}
        except ErrorNegocio as error:
            return {"id": identificador, "estado": "rechazada", "codigo": error.codigo, "mensaje": error.mensaje}

    def _guardar(self, vendedor: Usuario, dispositivo_id: int, venta: dict) -> str:
        try:
            with self._db.transaccion() as cur:
                precio_vigente = self._precios.vigente_en(cur, venta["fecha"])
                registro_id = self._sumar_tanques(cur, vendedor.id, venta)
                if not self._insertar_venta(cur, registro_id, vendedor.id, dispositivo_id, venta, precio_vigente):
                    raise _Duplicada()
                if venta["forma_pago"] == "Transferencia":
                    cur.execute("INSERT INTO comprobantes (venta_id, sha256) VALUES (%s, %s)",
                                (venta["id"], venta["sha256"]))
            return "aceptada"
        except _Duplicada:
            return "duplicada"
        except UniqueViolation:
            raise ErrorNegocio(
                "conflicto",
                f"La fila {venta['fila']} de la hoja {venta['hoja']} ya está ocupada por otra cédula.",
                409,
            ) from None

    def _quitar_de_la_hoja(self, cur, registro: dict) -> None:
        """La línea anulada sale de la hoja y las filas siguientes suben una posición, sin huecos.

        Se bloquea toda la hoja del día y se suben las filas en orden (de la más baja a la más alta),
        así cada fila ocupa el lugar que acaba de quedar libre.
        """
        if registro["fila"] is None:
            return
        cur.execute(
            "SELECT id, fila FROM registros_diarios WHERE vendedor_id = %s AND fecha = %s AND hoja = %s "
            "AND fila IS NOT NULL FOR UPDATE",
            (registro["vendedor_id"], registro["fecha"], registro["hoja"]),
        )
        posteriores = [f for f in cur.fetchall() if f["fila"] > registro["fila"]]
        cur.execute("UPDATE registros_diarios SET fila_original = fila, fila = NULL WHERE id = %s",
                    (registro["id"],))
        for fila in sorted(posteriores, key=lambda f: f["fila"]):
            cur.execute("UPDATE registros_diarios SET fila = fila - 1 WHERE id = %s", (fila["id"],))

    def _sumar_tanques(self, cur, vendedor_id: int, venta: dict) -> int:
        cur.execute(
            "INSERT INTO registros_diarios (cedula, fecha, tanques, vendedor_id, hoja, fila) "
            # Nunca se deja un hueco en la hoja: como mucho, la fila siguiente a la última ocupada.
            "VALUES (%s, %s, %s, %s, %s, LEAST(%s, (SELECT COALESCE(MAX(fila), 0) + 1 FROM registros_diarios "
            "WHERE vendedor_id = %s AND fecha = %s AND hoja = %s))) "
            "ON CONFLICT (cedula, fecha) DO UPDATE SET tanques = registros_diarios.tanques + EXCLUDED.tanques, "
            "hoja = CASE WHEN registros_diarios.fila IS NULL THEN EXCLUDED.hoja ELSE registros_diarios.hoja END, "
            "fila_original = CASE WHEN registros_diarios.fila IS NULL THEN NULL ELSE registros_diarios.fila_original END, "
            "fila = COALESCE(registros_diarios.fila, EXCLUDED.fila) "
            "WHERE registros_diarios.tanques + EXCLUDED.tanques <= %s "
            "RETURNING id",
            (venta["cedula"], venta["fecha"], venta["cantidad"], vendedor_id, venta["hoja"], venta["fila"],
             vendedor_id, venta["fecha"], venta["hoja"], L.TANQUES_MAX_POR_DIA),
        )
        fila = cur.fetchone()
        if fila is None:  # solo ocurre cuando la cédula ya llegó al máximo ese día
            raise ErrorNegocio(
                "conflicto",
                f"Esta cédula ya tiene {L.TANQUES_MAX_POR_DIA} tanques registrados hoy.",
                409,
            )
        return fila["id"]

    def _insertar_venta(self, cur, registro_id, vendedor_id, dispositivo_id, venta, precio_vigente) -> bool:
        revision = precio_vigente is None or precio_vigente != venta["precio_centavos"]
        cur.execute(
            "INSERT INTO ventas (id, registro_id, vendedor_id, dispositivo_id, fecha_venta, cantidad, "
            "precio_centavos, total_centavos, forma_pago, requiere_revision) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s) ON CONFLICT (id) DO NOTHING RETURNING id",
            (venta["id"], registro_id, vendedor_id, dispositivo_id, venta["fecha"], venta["cantidad"],
             venta["precio_centavos"], venta["precio_centavos"] * venta["cantidad"], venta["forma_pago"], revision),
        )
        return cur.fetchone() is not None

    # ------------------------------------------------------------ comprobante

    def guardar_foto(self, usuario: Usuario, venta_id: str, contenido: bytes) -> str:
        """Recibe la foto de una transferencia. Solo se acepta un JPEG cuyo SHA-256 coincide con el registrado.

        Queda 'pendiente' hasta que Google Drive confirme la copia. Devuelve 'guardada' o 'ya_subida'.
        """
        if not 1 <= len(contenido) <= L.BYTES_FOTO_MAX:
            raise ErrorNegocio("cuerpo_demasiado_grande", "La foto debe pesar hasta 2 MB", 413)
        if not contenido.startswith(b"\xff\xd8\xff"):  # cabecera JPEG real, no solo la extensión
            raise datos_invalidos("El archivo no es una foto JPEG.")
        huella = hashlib.sha256(contenido).hexdigest()
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT v.vendedor_id, v.forma_pago, c.sha256, c.estado FROM ventas v "
                "JOIN comprobantes c ON c.venta_id = v.id WHERE v.id = %s FOR UPDATE OF c",
                (venta_id,),
            )
            fila = cur.fetchone()
            if fila is None or (usuario.rol != "admin" and fila["vendedor_id"] != usuario.id):
                raise ErrorNegocio("no_encontrado", "Venta no encontrada", 404)
            if fila["estado"] == "subido":
                return "ya_subida"
            if huella != fila["sha256"]:
                raise datos_invalidos("La foto no coincide con el SHA-256 registrado para esta venta.")
            cur.execute("UPDATE comprobantes SET contenido = %s WHERE venta_id = %s", (contenido, venta_id))
        return "guardada"

    # ------------------------------------------------------------ consulta

    def listar(self, usuario: Usuario, desde, hasta, vendedor_id: int | None, limite: int) -> list[dict]:
        """Ventas en un rango de fechas. Un vendedor solo ve las suyas; el administrador ve todas."""
        if usuario.rol != "admin":
            vendedor_id = usuario.id
        with self._db.transaccion() as cur:
            cur.execute(
                "SELECT v.id, v.fecha_venta, v.vendedor_id, v.cantidad, v.precio_centavos, v.total_centavos, "
                "v.forma_pago, v.anulada_en, v.requiere_revision, r.cedula, r.hoja, "
                "COALESCE(r.fila, r.fila_original) AS fila "
                "FROM ventas v JOIN registros_diarios r ON r.id = v.registro_id "
                "WHERE v.fecha_venta BETWEEN %s AND %s AND (%s::bigint IS NULL OR v.vendedor_id = %s) "
                "ORDER BY v.recibida_en DESC LIMIT %s",
                (desde, hasta, vendedor_id, vendedor_id, limite),
            )
            return [
                {**fila, "fecha_venta": fila["fecha_venta"].isoformat(),
                 "anulada": fila["anulada_en"] is not None, "anulada_en": None}
                for fila in cur.fetchall()
            ]

    # ------------------------------------------------------------ anulación

    def anular_lote(self, usuario: Usuario, ids: list[str]) -> list[dict]:
        """Anula varias ventas. Cada una se resuelve por separado: una rechazada no impide las demás."""
        resultados = []
        for venta_id in ids:
            try:
                resultados.append({"id": venta_id, "estado": self.anular(usuario, venta_id)})
            except ErrorNegocio as error:
                resultados.append({"id": venta_id, "estado": "rechazada",
                                   "codigo": error.codigo, "mensaje": error.mensaje})
        return resultados

    def anular(self, usuario: Usuario, venta_id: str) -> str:
        """Anula una venta propia (o cualquiera, si es administrador). Devuelve 'anulada' o 'ya_anulada'.

        Orden de bloqueo: primero el registro del día, después la venta (el mismo orden que al vender).
        Así, dos anulaciones a la vez: la segunda espera, y su UPDATE ya ve la venta anulada por la primera.
        """
        with self._db.transaccion() as cur:
            cur.execute("SELECT registro_id, vendedor_id FROM ventas WHERE id = %s", (venta_id,))
            base = cur.fetchone()
            # Una venta ajena responde igual que una inexistente: no se revela que existe
            if base is None or (usuario.rol != "admin" and base["vendedor_id"] != usuario.id):
                raise ErrorNegocio("no_encontrado", "Venta no encontrada", 404)
            cur.execute("SELECT id, hoja, fecha, fila, vendedor_id FROM registros_diarios WHERE id = %s FOR UPDATE",
                        (base["registro_id"],))
            registro = cur.fetchone()
            cur.execute(
                "UPDATE ventas SET anulada_en = now() WHERE id = %s AND anulada_en IS NULL RETURNING cantidad",
                (venta_id,),
            )
            anulada = cur.fetchone()
            if anulada is None:
                return "ya_anulada"
            cur.execute("UPDATE registros_diarios SET tanques = tanques - %s WHERE id = %s RETURNING tanques",
                        (anulada["cantidad"], base["registro_id"]))
            if cur.fetchone()["tanques"] == 0:
                self._quitar_de_la_hoja(cur, registro)
        self._auditoria.registrar(usuario.id, "venta.anulada", venta_id)
        return "anulada"

def validar_venta(datos) -> dict:
    """Valida una venta que llega del teléfono. Lanza ValidationError con el motivo."""
    if not isinstance(datos, dict):
        raise ValidationError("Cada venta debe ser un objeto JSON.")
    limpio = {
        "id": v.id_venta(datos),
        "cedula": v.cedula(datos),
        "cantidad": v.entero(datos, "cantidad", 1, L.TANQUES_MAX_POR_VENTA),
        "forma_pago": v.forma_de_pago(datos),
        "precio_centavos": v.precio_centavos(datos),
        "fecha": v.fecha_iso(datos.get("fecha")),
        "hoja": v.entero(datos, "hoja", 1, L.HOJA_MAX),
        "fila": v.entero(datos, "fila", 1, L.FILAS_POR_HOJA),
    }
    hoy = hoy_ecuador()
    if not hoy - timedelta(days=DIAS_HACIA_ATRAS) <= limpio["fecha"] <= hoy:
        raise ValidationError("La fecha de la venta está fuera del rango permitido (últimos 7 días).")
    if limpio["forma_pago"] == "Transferencia":
        limpio["sha256"] = v.sha256_valido(datos)  # la foto del comprobante es obligatoria en transferencias
    return limpio
