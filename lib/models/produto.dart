/// Categorias permitidas (lista fechada).
const List<String> categoriasProduto = [
  'racao',
  'semente',
  'acessorio',
  'gaiola',
  'veterinario',
  'outros',
];

const Map<String, String> nomesCategoria = {
  'racao': 'Ração',
  'semente': 'Semente',
  'acessorio': 'Acessório',
  'gaiola': 'Gaiola',
  'veterinario': 'Veterinário',
  'outros': 'Outros',
};

const List<String> unidadesProduto = ['un', 'kg', 'pct', 'sc'];

/// Entidade Produto: base do estoque, das vendas e dos alertas.
class Produto {
  final int? id;
  final String nome;
  final String categoria;
  final String unidade;
  final int precoCusto; // centavos
  final int precoVenda; // centavos
  final int quantidade;
  final int estoqueMinimo;
  final DateTime? dataValidade;
  final bool ativo;

  const Produto({
    this.id,
    required this.nome,
    required this.categoria,
    required this.unidade,
    required this.precoCusto,
    required this.precoVenda,
    required this.quantidade,
    required this.estoqueMinimo,
    this.dataValidade,
    this.ativo = true,
  });

  bool get estoqueBaixo => quantidade <= estoqueMinimo;

  /// Dias até o vencimento (negativo se já venceu). Null se não perecível.
  int? diasParaVencer(DateTime hoje) {
    if (dataValidade == null) return null;
    final h = DateTime(hoje.year, hoje.month, hoje.day);
    final v = DateTime(dataValidade!.year, dataValidade!.month, dataValidade!.day);
    return v.difference(h).inDays;
  }

  bool vencendo(DateTime hoje, {int dias = 30}) {
    final d = diasParaVencer(hoje);
    return d != null && d <= dias;
  }

  Produto copyWith({
    int? id,
    String? nome,
    String? categoria,
    String? unidade,
    int? precoCusto,
    int? precoVenda,
    int? quantidade,
    int? estoqueMinimo,
    DateTime? dataValidade,
    bool? ativo,
  }) =>
      Produto(
        id: id ?? this.id,
        nome: nome ?? this.nome,
        categoria: categoria ?? this.categoria,
        unidade: unidade ?? this.unidade,
        precoCusto: precoCusto ?? this.precoCusto,
        precoVenda: precoVenda ?? this.precoVenda,
        quantidade: quantidade ?? this.quantidade,
        estoqueMinimo: estoqueMinimo ?? this.estoqueMinimo,
        dataValidade: dataValidade ?? this.dataValidade,
        ativo: ativo ?? this.ativo,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id_produto': id,
        'nome': nome,
        'categoria': categoria,
        'unidade': unidade,
        'preco_custo': precoCusto,
        'preco_venda': precoVenda,
        'quantidade_estoque': quantidade,
        'estoque_minimo': estoqueMinimo,
        'data_validade': dataValidade == null
            ? null
            : '${dataValidade!.year.toString().padLeft(4, '0')}-'
                '${dataValidade!.month.toString().padLeft(2, '0')}-'
                '${dataValidade!.day.toString().padLeft(2, '0')}',
        'ativo': ativo ? 1 : 0,
      };

  factory Produto.fromMap(Map<String, Object?> m) => Produto(
        id: m['id_produto'] as int?,
        nome: m['nome'] as String,
        categoria: m['categoria'] as String,
        unidade: m['unidade'] as String,
        precoCusto: m['preco_custo'] as int,
        precoVenda: m['preco_venda'] as int,
        quantidade: m['quantidade_estoque'] as int,
        estoqueMinimo: m['estoque_minimo'] as int,
        dataValidade: m['data_validade'] == null
            ? null
            : DateTime.parse(m['data_validade'] as String),
        ativo: (m['ativo'] as int) == 1,
      );
}
