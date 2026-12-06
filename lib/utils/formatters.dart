import 'package:intl/intl.dart';

/// Formatação no padrão brasileiro. Valores em centavos (inteiro).
class Fmt {
  Fmt._();

  static final NumberFormat _moeda =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
  static final NumberFormat _qtd = NumberFormat('#,##0.###', 'pt_BR');
  static final DateFormat _data = DateFormat('dd/MM/yyyy');
  static final DateFormat _dataHora = DateFormat('dd/MM/yyyy HH:mm');
  static final DateFormat _hora = DateFormat('HH:mm');

  static const List<String> meses = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho',
    'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro'
  ];
  static const List<String> mesesCurto = [
    'jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'
  ];
  static const List<String> diasSemana = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  /// 5980 -> "R$ 59,80"
  static String moeda(num centavos) =>
      _moeda.format(centavos / 100).replaceAll(' ', ' ');

  /// Valor curto para gráficos: 1234500 -> "R$ 12,3 mil"
  static String moedaCurta(num centavos) {
    final r = centavos / 100;
    if (r.abs() >= 1000) {
      return 'R\$ ${(r / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil';
    }
    return 'R\$ ${r.round()}';
  }

  /// 1.5 -> "1,5"
  static String qtd(num q) => _qtd.format(q);

  static String percentual(num fracao, {int casas = 1}) =>
      '${(fracao * 100).toStringAsFixed(casas).replaceAll('.', ',')}%';

  static String data(DateTime d) => _data.format(d);
  static String dataHora(DateTime d) => _dataHora.format(d);
  static String hora(DateTime d) => _hora.format(d);
  static String mesAno(DateTime d) => '${meses[d.month - 1]}/${d.year}';
  static String mesAnoCurto(DateTime d) =>
      '${mesesCurto[d.month - 1]}/${d.year.toString().substring(2)}';

  /// "29,90", "29.90", "1.234,56", "R$ 10" -> centavos. Null se inválido.
  static int? centavosDeTexto(String? texto) {
    if (texto == null) return null;
    var s = texto.replaceAll('R\$', '').replaceAll(' ', '').trim();
    if (s.isEmpty) return null;
    final negativo = s.startsWith('-');
    s = s.replaceAll('-', '');
    if (s.contains(',')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    }
    final v = double.tryParse(s);
    if (v == null || v.isNaN || v.isInfinite) return null;
    final c = (v * 100).round();
    return negativo ? -c : c;
  }

  /// "1,500" -> 1.5 ; "2" -> 2.0. Null se inválido.
  static double? numeroDeTexto(String? texto) {
    if (texto == null) return null;
    var s = texto.trim();
    if (s.isEmpty) return null;
    if (s.contains(',')) s = s.replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(s);
  }

  /// Data ISO (aaaa-mm-dd) usada no banco.
  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime inicioDoDia(DateTime d) => DateTime(d.year, d.month, d.day);
}
