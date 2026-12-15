import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// Descarga un archivo (CSV o PDF) desde el navegador, sin paquetes extra, igual que kuntur-ec.
void descargarArchivo(String nombre, Uint8List bytes, String tipo) {
  final partes = <JSAny>[bytes.toJS].toJS;
  final opciones = {'type': tipo}.jsify()! as JSObject;
  final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>(partes, opciones);
  final url = (globalContext['URL'] as JSObject).callMethod<JSString>('createObjectURL'.toJS, blob);
  final doc = globalContext['document'] as JSObject;
  final enlace = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  enlace['href'] = url;
  enlace['download'] = nombre.toJS;
  final cuerpo = doc['body'] as JSObject;
  cuerpo.callMethod<JSAny?>('appendChild'.toJS, enlace);
  enlace.callMethod<JSAny?>('click'.toJS);
  cuerpo.callMethod<JSAny?>('removeChild'.toJS, enlace);
}
