import 'dart:typed_data';

import '../utils/formatters.dart';
import 'enums.dart';

double _d(Object? v) => v == null ? 0 : (v as num).toDouble();
int _i(Object? v) => v == null ? 0 : (v as num).toInt();
DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String);

// ----------------------------------------------------------------- Produto
class Produto {
  final int? id;
  final String nome;
  final String categoria;
  final String? subcategoria;
  final String? especie;
  final String? marca;
  final String formaVenda;
  final String? codigoBarras;
  final int precoCusto;
  final int precoVenda;
  final double quantidade;
  final double estoqueMinimo;
  final double? estoqueMaximo;
  final String? localizacao;
  final DateTime? dataValidade;
  final Uint8List? foto;
  final bool cadastroIncompleto;
  final bool ativo;
  final String? departamento;
  final int? idFornecedor;
  final String? nomeFornecedor; // só leitura (junção)

  const Produto({
    this.id,
    required this.nome,
    this.categoria = 'outros',
    this.subcategoria,
    this.especie,
    this.marca,
    this.formaVenda = 'und_pct',
    this.codigoBarras,
    this.precoCusto = 0,
    required this.precoVenda,
    this.quantidade = 0,
    this.estoqueMinimo = 0,
    this.estoqueMaximo,
    this.localizacao,
    this.dataValidade,
    this.foto,
    this.cadastroIncompleto = false,
    this.ativo = true,
    this.departamento,
    this.idFornecedor,
    this.nomeFornecedor,
  });

  /// Departamento escolhido ou, se vazio, o sugerido pela categoria.
  String get depto =>
      departamento ??
      departamentoSugerido(categoria: categoria, especie: especie, formaVenda: formaVenda, subcategoria: subcategoria);

  bool get estoqueBaixo => quantidade <= estoqueMinimo;
  bool get granel => formaVenda == 'granel';
  int get margem => precoVenda - precoCusto;
  double get margemPercentual => precoVenda == 0 ? 0 : margem / precoVenda;

  int? diasParaVencer(DateTime hoje) {
    if (dataValidade == null) return null;
    return Fmt.inicioDoDia(dataValidade!).difference(Fmt.inicioDoDia(hoje)).inDays;
  }

  bool vencendo(DateTime hoje, {int dias = 30}) {
    final d = diasParaVencer(hoje);
    return d != null && d <= dias;
  }

  Produto copyWith({
    int? id,
    String? nome,
    String? categoria,
    String? subcategoria,
    String? especie,
    String? marca,
    String? formaVenda,
    String? codigoBarras,
    int? precoCusto,
    int? precoVenda,
    double? quantidade,
    double? estoqueMinimo,
    double? estoqueMaximo,
    String? localizacao,
    DateTime? dataValidade,
    Uint8List? foto,
    bool? cadastroIncompleto,
    bool? ativo,
    String? departamento,
    int? idFornecedor,
  }) =>
      Produto(
        id: id ?? this.id,
        nome: nome ?? this.nome,
        categoria: categoria ?? this.categoria,
        subcategoria: subcategoria ?? this.subcategoria,
        especie: especie ?? this.especie,
        marca: marca ?? this.marca,
        formaVenda: formaVenda ?? this.formaVenda,
        codigoBarras: codigoBarras ?? this.codigoBarras,
        precoCusto: precoCusto ?? this.precoCusto,
        precoVenda: precoVenda ?? this.precoVenda,
        quantidade: quantidade ?? this.quantidade,
        estoqueMinimo: estoqueMinimo ?? this.estoqueMinimo,
        estoqueMaximo: estoqueMaximo ?? this.estoqueMaximo,
        localizacao: localizacao ?? this.localizacao,
        dataValidade: dataValidade ?? this.dataValidade,
        foto: foto ?? this.foto,
        cadastroIncompleto: cadastroIncompleto ?? this.cadastroIncompleto,
        ativo: ativo ?? this.ativo,
        departamento: departamento ?? this.departamento,
        idFornecedor: idFornecedor ?? this.idFornecedor,
        nomeFornecedor: nomeFornecedor,
      );

  /// Mapa para gravação. A quantidade em estoque NÃO é gravada aqui:
  /// ela só muda por movimentação de estoque.
  Map<String, Object?> toMap() => {
        if (id != null) 'id_produto': id,
        'nome': nome.trim(),
        'categoria': categoria,
        'subcategoria': _vazio(subcategoria),
        'especie': especie,
        'marca': _vazio(marca),
        'forma_venda': formaVenda,
        'codigo_barras': _vazio(codigoBarras),
        'preco_custo': precoCusto,
        'preco_venda': precoVenda,
        'estoque_minimo': estoqueMinimo,
        'estoque_maximo': estoqueMaximo,
        'localizacao': _vazio(localizacao),
        'data_validade': dataValidade == null ? null : Fmt.iso(dataValidade!),
        'foto': foto,
        'cadastro_incompleto': cadastroIncompleto ? 1 : 0,
        'ativo': ativo ? 1 : 0,
        'departamento': departamento,
        'id_fornecedor': idFornecedor,
      };

  factory Produto.fromMap(Map<String, Object?> m) => Produto(
        id: m['id_produto'] as int?,
        nome: m['nome'] as String,
        categoria: m['categoria'] as String? ?? 'outros',
        subcategoria: m['subcategoria'] as String?,
        especie: m['especie'] as String?,
        marca: m['marca'] as String?,
        formaVenda: m['forma_venda'] as String? ?? 'und_pct',
        codigoBarras: m['codigo_barras'] as String?,
        precoCusto: _i(m['preco_custo']),
        precoVenda: _i(m['preco_venda']),
        quantidade: _d(m['quantidade_estoque']),
        estoqueMinimo: _d(m['estoque_minimo']),
        estoqueMaximo: m['estoque_maximo'] == null ? null : _d(m['estoque_maximo']),
        localizacao: m['localizacao'] as String?,
        dataValidade: _dt(m['data_validade']),
        foto: m['foto'] as Uint8List?,
        cadastroIncompleto: _i(m['cadastro_incompleto']) == 1,
        ativo: _i(m['ativo']) == 1,
        departamento: m['departamento'] as String?,
        idFornecedor: m['id_fornecedor'] as int?,
        nomeFornecedor: m['nome_fornecedor'] as String?,
      );
}

String? _vazio(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

// ----------------------------------------------------------------- Cliente
class Cliente {
  final int? id;
  final String nome;
  final String? telefone;
  final String? observacao;
  final DateTime? nascimento;
  final String? documento;
  final String? endereco;
  final String? animais;
  final int limiteCredito;
  final bool consenteContato;
  final Uint8List? foto;
  final bool ativo;
  final DateTime criadoEm;

  const Cliente({
    this.id,
    required this.nome,
    this.telefone,
    this.observacao,
    this.nascimento,
    this.documento,
    this.endereco,
    this.animais,
    this.limiteCredito = 0,
    this.consenteContato = false,
    this.foto,
    this.ativo = true,
    required this.criadoEm,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id_cliente': id,
        'nome': nome.trim(),
        'telefone': _vazio(telefone),
        'observacao': _vazio(observacao),
        'nascimento': nascimento == null ? null : Fmt.iso(nascimento!),
        'documento': _vazio(documento),
        'endereco': _vazio(endereco),
        'animais': _vazio(animais),
        'limite_credito': limiteCredito,
        'consente_contato': consenteContato ? 1 : 0,
        'foto': foto,
        'ativo': ativo ? 1 : 0,
        'criado_em': criadoEm.toIso8601String(),
      };

  factory Cliente.fromMap(Map<String, Object?> m) => Cliente(
        id: m['id_cliente'] as int?,
        nome: m['nome'] as String,
        telefone: m['telefone'] as String?,
        observacao: m['observacao'] as String?,
        nascimento: _dt(m['nascimento']),
        documento: m['documento'] as String?,
        endereco: m['endereco'] as String?,
        animais: m['animais'] as String?,
        limiteCredito: _i(m['limite_credito']),
        consenteContato: _i(m['consente_contato']) == 1,
        foto: m['foto'] as Uint8List?,
        ativo: _i(m['ativo']) == 1,
        criadoEm: _dt(m['criado_em']) ?? DateTime(2025),
      );
}

// -------------------------------------------------------------- Fornecedor
class Fornecedor {
  final int? id;
  final String nome;
  final String? documento;
  final String? contato;
  final String? telefone;
  final String? email;
  final String? cidade;
  final int? prazoEntregaDias;
  final String? condicaoPagamento;
  final String? pix;
  final String? observacao;
  final bool ativo;
  final String? apelido; // nome pelo qual a loja conhece (ex.: "Fabinho Morcego")

  const Fornecedor({
    this.id,
    required this.nome,
    this.apelido,
    this.documento,
    this.contato,
    this.telefone,
    this.email,
    this.cidade,
    this.prazoEntregaDias,
    this.condicaoPagamento,
    this.pix,
    this.observacao,
    this.ativo = true,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id_fornecedor': id,
        'nome': nome.trim(),
        'documento': _vazio(documento),
        'contato': _vazio(contato),
        'telefone': _vazio(telefone),
        'email': _vazio(email),
        'cidade': _vazio(cidade),
        'prazo_entrega_dias': prazoEntregaDias,
        'condicao_pagamento': _vazio(condicaoPagamento),
        'pix': _vazio(pix),
        'observacao': _vazio(observacao),
        'ativo': ativo ? 1 : 0,
        'apelido': _vazio(apelido),
      };

  /// Nome para exibir: "Apelido (Razão social)" quando houver apelido.
  String get exibicao => (apelido == null || apelido!.trim().isEmpty) ? nome : '${apelido!} ($nome)';

  factory Fornecedor.fromMap(Map<String, Object?> m) => Fornecedor(
        id: m['id_fornecedor'] as int?,
        nome: m['nome'] as String,
        documento: m['documento'] as String?,
        contato: m['contato'] as String?,
        telefone: m['telefone'] as String?,
        email: m['email'] as String?,
        cidade: m['cidade'] as String?,
        prazoEntregaDias: m['prazo_entrega_dias'] as int?,
        condicaoPagamento: m['condicao_pagamento'] as String?,
        pix: m['pix'] as String?,
        observacao: m['observacao'] as String?,
        ativo: _i(m['ativo']) == 1,
        apelido: m['apelido'] as String?,
      );
}

// ----------------------------------------------------------------- Usuário
class Usuario {
  final int id;
  final String nome;
  final String login;
  final String perfil; // master | vendedor | personalizado
  final Map<String, int> permissoes;
  final String? email;
  final String? telefone;
  final String? cargo;
  final Uint8List? foto;
  final bool ativo;
  final DateTime? ultimoAcesso;

  const Usuario({
    required this.id,
    required this.nome,
    required this.login,
    required this.perfil,
    this.permissoes = const {},
    this.email,
    this.telefone,
    this.cargo,
    this.foto,
    this.ativo = true,
    this.ultimoAcesso,
  });

  bool get master => perfil == 'master';

  String get rotuloPerfil => switch (perfil) {
        'master' => 'Administrador master',
        'vendedor' => 'Vendedor',
        _ => 'Personalizado',
      };
}

// ------------------------------------------------------------------- Venda
class ItemVenda {
  final int? idProduto;
  final String descricao;
  final String formaVenda;
  final double quantidade;
  final int precoUnitario;
  final int custoUnitario;

  const ItemVenda({
    this.idProduto,
    required this.descricao,
    this.formaVenda = 'und_pct',
    required this.quantidade,
    required this.precoUnitario,
    this.custoUnitario = 0,
  });

  int get subtotal => (quantidade * precoUnitario).round();
  int get lucro => (quantidade * (precoUnitario - custoUnitario)).round();
}

class Venda {
  final int? id;
  final DateTime dataHora;
  final String formaPagamento;
  final String statusPagamento;
  final int valorBruto;
  final int desconto;
  final int valorTotal;
  final int lucroTotal;
  final String status;
  final int? idCliente;
  final String? nomeCliente;
  final List<ItemVenda> itens;

  const Venda({
    this.id,
    required this.dataHora,
    required this.formaPagamento,
    this.statusPagamento = 'finalizado',
    this.valorBruto = 0,
    this.desconto = 0,
    required this.valorTotal,
    this.lucroTotal = 0,
    this.status = 'concluida',
    this.idCliente,
    this.nomeCliente,
    this.itens = const [],
  });

  factory Venda.fromMap(Map<String, Object?> m) => Venda(
        id: m['id_venda'] as int?,
        dataHora: DateTime.parse(m['data_hora'] as String),
        formaPagamento: m['forma_pagamento'] as String,
        statusPagamento: m['status_pagamento'] as String? ?? 'finalizado',
        valorBruto: _i(m['valor_bruto']),
        desconto: _i(m['desconto']),
        valorTotal: _i(m['valor_total']),
        lucroTotal: _i(m['lucro_total']),
        status: m['status'] as String? ?? 'concluida',
        idCliente: m['id_cliente'] as int?,
        nomeCliente: (m['nome_cliente'] ?? m['nome_cliente_livre']) as String?,
      );
}

// ------------------------------------------------- Lançamento (livro caixa)
class Lancamento {
  final int? id;
  final String tipo; // entrada | saida
  final int valor;
  final String descricao;
  final String formaPagamento;
  final String? destino;
  final DateTime dataHora;
  final int? idVenda;
  final int? idConta;
  final String? observacao;

  const Lancamento({
    this.id,
    required this.tipo,
    required this.valor,
    required this.descricao,
    required this.formaPagamento,
    this.destino,
    required this.dataHora,
    this.idVenda,
    this.idConta,
    this.observacao,
  });

  bool get entrada => tipo == 'entrada';

  factory Lancamento.fromMap(Map<String, Object?> m) => Lancamento(
        id: m['id_movimento'] as int?,
        tipo: m['tipo'] as String,
        valor: _i(m['valor']),
        descricao: m['descricao'] as String,
        formaPagamento: m['forma_pagamento'] as String,
        destino: m['destino'] as String?,
        dataHora: DateTime.parse(m['data_hora'] as String),
        idVenda: m['id_venda'] as int?,
        idConta: m['id_conta'] as int?,
        observacao: m['observacao'] as String?,
      );
}

// ------------------------------------------------------------------- Conta
class Conta {
  final int? id;
  final String tipo; // pagar | receber
  final String descricao;
  final int? idCliente;
  final int? idFornecedor;
  final String? nomePessoa;
  final String? destino;
  final int valor;
  final int valorPago;
  final DateTime vencimento;
  final DateTime? dataPagamento;
  final String? parcela;
  final String status; // aberta | paga | cancelada
  final String? origem;
  final bool recorrente;

  const Conta({
    this.id,
    required this.tipo,
    required this.descricao,
    this.idCliente,
    this.idFornecedor,
    this.nomePessoa,
    this.destino,
    required this.valor,
    this.valorPago = 0,
    required this.vencimento,
    this.dataPagamento,
    this.parcela,
    this.status = 'aberta',
    this.origem,
    this.recorrente = false,
  });

  int get saldo => valor - valorPago;

  /// Situação para a tela: Paga, Cancelada, Vencida, Vence hoje, Em aberto, Parcial.
  String situacao(DateTime hoje) {
    if (status == 'paga') return 'Paga';
    if (status == 'cancelada') return 'Cancelada';
    final d = Fmt.inicioDoDia(vencimento).difference(Fmt.inicioDoDia(hoje)).inDays;
    if (d < 0) return 'Vencida';
    if (d == 0) return 'Vence hoje';
    if (valorPago > 0) return 'Paga parcialmente';
    return 'Em aberto';
  }

  factory Conta.fromMap(Map<String, Object?> m) => Conta(
        id: m['id_conta'] as int?,
        tipo: m['tipo'] as String,
        descricao: m['descricao'] as String,
        idCliente: m['id_cliente'] as int?,
        idFornecedor: m['id_fornecedor'] as int?,
        nomePessoa: m['nome_pessoa'] as String?,
        destino: m['destino'] as String?,
        valor: _i(m['valor']),
        valorPago: _i(m['valor_pago']),
        vencimento: DateTime.parse(m['vencimento'] as String),
        dataPagamento: _dt(m['data_pagamento']),
        parcela: m['parcela'] as String?,
        status: m['status'] as String,
        origem: m['origem'] as String?,
        recorrente: _i(m['recorrente']) == 1,
      );
}

/// Período de consulta [inicio, fim).
class Periodo {
  final DateTime inicio;
  final DateTime fim;
  final String rotulo;
  const Periodo(this.inicio, this.fim, this.rotulo);

  static Periodo dia(DateTime d) {
    final i = Fmt.inicioDoDia(d);
    return Periodo(i, i.add(const Duration(days: 1)), Fmt.data(i));
  }

  static Periodo mes(int ano, int mes) =>
      Periodo(DateTime(ano, mes), DateTime(ano, mes + 1), '${Fmt.meses[mes - 1]}/$ano');

  static Periodo ano(int ano) => Periodo(DateTime(ano), DateTime(ano + 1), 'Ano $ano');

  static Periodo ultimosDias(DateTime hoje, int dias) {
    final f = Fmt.inicioDoDia(hoje).add(const Duration(days: 1));
    return Periodo(f.subtract(Duration(days: dias)), f, 'Últimos $dias dias');
  }

  static Periodo intervalo(DateTime de, DateTime ate) => Periodo(Fmt.inicioDoDia(de),
      Fmt.inicioDoDia(ate).add(const Duration(days: 1)), '${Fmt.data(de)} a ${Fmt.data(ate)}');

  List<Object> get args => [inicio.toIso8601String(), fim.toIso8601String()];

  /// Período anterior com a mesma duração (para comparação ▲ ▼).
  Periodo get anterior {
    final dur = fim.difference(inicio);
    return Periodo(inicio.subtract(dur), inicio, 'período anterior');
  }

  int get dias => fim.difference(inicio).inDays;
}
