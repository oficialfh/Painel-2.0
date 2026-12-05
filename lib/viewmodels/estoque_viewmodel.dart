import 'package:flutter/foundation.dart';

import '../data/produto_repository.dart';
import '../models/produto.dart';
import '../services/sessao.dart';
import '../utils/validators.dart';

/// Regras de cadastro de produtos e geração de alertas (RF02 / RF06).
class EstoqueViewModel extends ChangeNotifier {
  final ProdutoRepository repo;
  final Sessao sessao;
  final DateTime Function() agora;

  EstoqueViewModel(this.repo, this.sessao, {DateTime Function()? agora})
      : agora = agora ?? DateTime.now;

  List<Produto> produtos = [];
  List<Produto> alertasEstoque = [];
  List<Produto> alertasValidade = [];
  Set<int> novosAlertas = {};

  Future<void> carregar({String filtro = ''}) async {
    produtos = await repo.listarAtivos(filtro: filtro);
    await atualizarAlertas();
  }

  /// Recalcula alertas. Produtos que entraram agora na lista de estoque baixo
  /// são marcados como "novos" (ex.: após uma venda).
  Future<void> atualizarAlertas() async {
    final antes = alertasEstoque.map((p) => p.id).toSet();
    alertasEstoque = await repo.estoqueBaixo();
    alertasValidade = await repo.vencendo(agora());
    novosAlertas = antes.isEmpty
        ? {}
        : alertasEstoque
            .map((p) => p.id!)
            .where((id) => !antes.contains(id))
            .toSet();
    notifyListeners();
  }

  /// Valida e salva um produto. Retorna mapa campo -> erro (vazio = sucesso).
  Future<Map<String, String>> salvar(Produto p) async {
    sessao.exigirAtiva();
    final erros = <String, String>{};
    final eNome = Validadores.texto(p.nome, campo: 'o nome do produto');
    if (eNome != null) erros['nome'] = eNome;
    if (!categoriasProduto.contains(p.categoria)) {
      erros['categoria'] = 'Escolha uma categoria.';
    }
    if (!unidadesProduto.contains(p.unidade)) {
      erros['unidade'] = 'Escolha uma unidade.';
    }
    final eCusto = Validadores.valorPositivo(p.precoCusto, campo: 'O preço de custo');
    if (eCusto != null) erros['precoCusto'] = eCusto;
    final eVenda = Validadores.valorPositivo(p.precoVenda, campo: 'O preço de venda');
    if (eVenda != null) erros['precoVenda'] = eVenda;
    final eQtd = Validadores.quantidade(p.quantidade);
    if (eQtd != null) erros['quantidade'] = eQtd;
    final eMin = Validadores.quantidade(p.estoqueMinimo);
    if (eMin != null) erros['estoqueMinimo'] = eMin;
    if (erros.isNotEmpty) return erros;

    final limpo = p.copyWith(nome: p.nome.trim());
    try {
      if (limpo.id == null) {
        await repo.inserir(limpo);
      } else {
        await repo.atualizar(limpo);
      }
    } on NomeDuplicadoException catch (e) {
      return {'nome': e.toString()};
    }
    await carregar();
    return {};
  }

  Future<void> desativar(int id) async {
    sessao.exigirAtiva();
    await repo.desativar(id);
    await carregar();
  }
}
