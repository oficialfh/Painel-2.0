import 'package:flutter/material.dart';

/// Cores e tema do app. Contraste mínimo de 4,5:1 nos textos e áreas de
/// toque de 48 dp (RNF04).
class Cores {
  Cores._();
  static const verde = Color(0xFF1E6B3A);
  static const verdeEscuro = Color(0xFF17592F);
  static const azul = Color(0xFF174E7A);
  static const amarelo = Color(0xFFF2B705);
  static const fundo = Color(0xFFF4F6F3);
  static const texto = Color(0xFF1B1F1C);
  static const textoSec = Color(0xFF4A524C);
  static const borda = Color(0xFFD5DBD6);
  static const alerta = Color(0xFF7A3A06);
  static const alertaFundo = Color(0xFFFFF4E5);
  static const alertaBorda = Color(0xFFF3C58A);
  static const perigo = Color(0xFFB42318);
  static const perigoTexto = Color(0xFF8A1B12);
  static const perigoFundo = Color(0xFFFDECEA);
  static const perigoBorda = Color(0xFFF1A9A0);
  static const okFundo = Color(0xFFE7F4EC);
  static const okBorda = Color(0xFF9FD2B1);

  static const degradeCabecalho = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [verde, verdeEscuro, azul],
    stops: [0, .55, 1],
  );
}

ThemeData temaApp() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Cores.verde, primary: Cores.verde),
    scaffoldBackgroundColor: Cores.fundo,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Cores.texto, displayColor: Cores.texto),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        side: const BorderSide(color: Cores.verde, width: 2),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF6B746D), width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    ),
  );
}
