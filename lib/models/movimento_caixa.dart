/// Movimento de caixa (entrada ou saída). Nunca é editado ou excluído:
/// correções são feitas por estorno.
class MovimentoCaixa {
  final int? id;
  final String tipo; // entrada | saida
  final int valor; // centavos, sempre positivo
  final String descricao;
  final String formaPagamento;
  final DateTime dataHora;
  final int? idVenda;

  const MovimentoCaixa({
    this.id,
    required this.tipo,
    required this.valor,
    required this.descricao,
    required this.formaPagamento,
    required this.dataHora,
    this.idVenda,
  });

  bool get entrada => tipo == 'entrada';

  Map<String, Object?> toMap() => {
        if (id != null) 'id_movimento': id,
        'tipo': tipo,
        'valor': valor,
        'descricao': descricao,
        'forma_pagamento': formaPagamento,
        'data_hora': dataHora.toIso8601String(),
        'id_venda': idVenda,
      };

  factory MovimentoCaixa.fromMap(Map<String, Object?> m) => MovimentoCaixa(
        id: m['id_movimento'] as int?,
        tipo: m['tipo'] as String,
        valor: m['valor'] as int,
        descricao: m['descricao'] as String,
        formaPagamento: m['forma_pagamento'] as String,
        dataHora: DateTime.parse(m['data_hora'] as String),
        idVenda: m['id_venda'] as int?,
      );
}
