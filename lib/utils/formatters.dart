import 'package:intl/intl.dart';

/// Formatação de valores monetários e datas no padrão brasileiro.
/// Valores são armazenados em centavos (inteiro) para evitar erros de arredondamento.
class Fmt {
  Fmt._();

  static final NumberFormat _moeda =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
  static final DateFormat _data = DateFormat('dd/MM/yyyy');
  static final DateFormat _dataHora = DateFormat('dd/MM/yyyy HH:mm');

  /// 5980 -> "R$ 59,80"
  static String moeda(int centavos) =>
      _moeda.format(centavos / 100).replaceAll(' ', ' ');

  static String data(DateTime d) => _data.format(d);

  static String dataHora(DateTime d) => _dataHora.format(d);

  /// Converte texto digitado ("29,90" ou "29.90") em centavos. Retorna null se inválido.
  static int? centavosDeTexto(String texto) {
    final limpo = texto.trim().replaceAll('R\$', '').replaceAll(' ', '');
    if (limpo.isEmpty) return null;
    final normalizado = limpo.replaceAll('.', '').replaceAll(',', '.');
    final valor = double.tryParse(
        limpo.contains(',') ? normalizado : limpo); // aceita 29.90 ou 29,90
    if (valor == null || valor.isNaN || valor.isInfinite) return null;
    return (valor * 100).round();
  }

  /// Data no formato ISO (aaaa-mm-dd) usado no banco.
  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
