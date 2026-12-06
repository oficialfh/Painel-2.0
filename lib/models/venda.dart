const List<String> formasPagamento = ['dinheiro', 'pix', 'debito', 'credito'];

const Map<String, String> nomesPagamento = {
  'dinheiro': 'Dinheiro',
  'pix': 'Pix',
  'debito': 'Débito',
  'credito': 'Crédito',
};

/// Item de uma venda. Preços são copiados do produto no momento da venda
/// para preservar o histórico de lucro.
class ItemVenda {
  final int? id;
  final int? idVenda;
  final int idProduto;
  final String nomeProduto;
  final int quantidade;
  final int precoUnitario; // centavos
  final int custoUnitario; // centavos

  const ItemVenda({
    this.id,
    this.idVenda,
    required this.idProduto,
    required this.nomeProduto,
    required this.quantidade,
    required this.precoUnitario,
    required this.custoUnitario,
  });

  int get subtotal => quantidade * precoUnitario;
  int get lucro => quantidade * (precoUnitario - custoUnitario);

  Map<String, Object?> toMap(int idVenda) => {
        'id_venda': idVenda,
        'id_produto': idProduto,
        'quantidade': quantidade,
        'preco_unitario': precoUnitario,
        'custo_unitario': custoUnitario,
        'subtotal': subtotal,
      };
}

class Venda {
  final int? id;
  final DateTime dataHora;
  final String formaPagamento;
  final int valorTotal;
  final int lucroTotal;
  final String status; // concluida | cancelada
  final List<ItemVenda> itens;
  final int? idCliente;
  final String? nomeCliente;

  const Venda({
    this.id,
    required this.dataHora,
    required this.formaPagamento,
    required this.valorTotal,
    required this.lucroTotal,
    this.status = 'concluida',
    this.itens = const [],
    this.idCliente,
    this.nomeCliente,
  });

  factory Venda.fromMap(Map<String, Object?> m) => Venda(
        id: m['id_venda'] as int,
        dataHora: DateTime.parse(m['data_hora'] as String),
        formaPagamento: m['forma_pagamento'] as String,
        valorTotal: m['valor_total'] as int,
        lucroTotal: m['lucro_total'] as int,
        status: m['status'] as String,
        idCliente: m['id_cliente'] as int?,
      );
}
