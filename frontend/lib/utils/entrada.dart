import 'package:flutter/services.dart';

/// Filtros de escritura que siguen las mismas reglas que la API (no dejan escribir lo que la API rechazaría).

/// Nombre de persona: letras (con tildes y ñ), espacios, apóstrofes, puntos y guiones.
final filtroNombre = FilteringTextInputFormatter.allow(RegExp(r"[\p{L} '’.\-]", unicode: true));

/// Usuario: minúsculas, dígitos y guion bajo. Las mayúsculas se convierten a minúsculas.
final filtroUsuario = TextInputFormatter.withFunction((antes, despues) {
  final limpio = despues.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
  return TextEditingValue(
    text: limpio,
    selection: TextSelection.collapsed(offset: limpio.length),
  );
});

/// Solo dígitos (PIN y número de cuenta).
final filtroDigitos = FilteringTextInputFormatter.digitsOnly;
