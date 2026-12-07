import 'package:flutter/material.dart';

/// Cores e tema do Painel 2.0 (mesma identidade do app 1.0: verde do
/// aviário, azul e amarelo). Contraste mínimo de 4,5:1 nos textos.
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
  static const azulFundo = Color(0xFFE8F0F8);

  /// Cores fortes dos indicadores (pedido do cliente): verde = normal/pago,
  /// laranja = estoque baixo/em aberto, vermelho = vencimento/vence hoje.
  /// Todas com contraste ≥ 4,5:1 para texto branco.
  static const verdeForte = Color(0xFF1B7A35);
  static const laranjaForte = Color(0xFFC2410C);
  static const vermelhoForte = Color(0xFFC62828);
  static const azulForte = Color(0xFF1F5FA8);

  /// Paleta categórica dos gráficos (verde, azul, âmbar, vinho, petróleo, cinza).
  static const serie = [
    Color(0xFF1E6B3A),
    Color(0xFF174E7A),
    Color(0xFFC98A00),
    Color(0xFF9B2C4A),
    Color(0xFF2A8C8C),
    Color(0xFF6B746D),
    Color(0xFF7A5AA6),
    Color(0xFFB4561C),
  ];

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
    colorScheme: ColorScheme.fromSeed(seedColor: Cores.verde, primary: Cores.verde, secondary: Cores.azul),
    scaffoldBackgroundColor: Cores.fundo,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Cores.texto, displayColor: Cores.texto),
    appBarTheme: const AppBarTheme(backgroundColor: Cores.verde, foregroundColor: Colors.white),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Cores.borda)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: const BorderSide(color: Cores.verde, width: 1.5),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF8A938C)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    ),
    dataTableTheme: const DataTableThemeData(
      headingTextStyle: TextStyle(fontWeight: FontWeight.w700, color: Cores.texto),
    ),
  );
}
