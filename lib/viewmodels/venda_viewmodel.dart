import 'package:flutter/foundation.dart';

import '../data/produto_repository.dart';
import '../data/venda_repository.dart';
import '../models/cliente.dart';
import '../models/produto.dart';
import '../models/venda.dart';
import '../services/sessao.dart';

/// Carrinho e finalização da venda (RF03 / RF04 / RF05).
class VendaViewModel extends ChangeNotifier {
  final VendaRepository vendas;
  final ProdutoRepository produtos;
  final Sessao sessao;
  final DateTime Function() agora;

  VendaViewModel(this.vendas, this.produtos, this.sessao,
      {DateTime Function()? agora})
      : agora = agora ?? DateTime.now;

  List<Produto> resultadosBusca = [];
  final Map<int, int> _quantidades = {}; // idProduto -> quantidade
  final Map<int, Produto> _produtosCarrinho = {};
  String? formaPagamento;
  Cliente? cliente; // opcional
  String? erroGeral;
  bool salvando = false;

  Map<int, int> get quantidades => Map.unmodifiable(_quantidades);

  /// Busca produtos para ADICIONAR à venda. Com o campo vazio, nada é listado:
  /// a tela mostra apenas os itens que o cliente está comprando (ajuste da rodada 1).
  Future<void> buscar(String texto) async {
    if (texto.trim().isEmpty) {
      resultadosBusca = [];
    } else {
      final achados = await produtos.listarAtivos(filtro: texto);
      resultadosBusca = achados.take(8).toList();
    }
    notifyListeners();
  }

  /// Adiciona 1 unidade do produto escolhido na busca e limpa os resultados.
  void adicionarDaBusca(Produto p) {
    aumentar(p);
    resultadosBusca = [];
    notifyListeners();
  }

  int quantidadeDe(int idProduto) => _quantidades[idProduto] ?? 0;

  /// Mensagem de erro do item, se a quantidade passar do estoque.
  String? erroDoItem(int idProduto) {
    final p = _produtosCarrinho[idProduto];
    final q = quantidadeDe(idProduto);
    if (p == null || q <= p.quantidade) return null;
    return 'Estoque insuficiente: restam ${p.quantidade} unidades. Diminua a quantidade.';
  }

  void definirQuantidade(Produto p, int q) {
    if (q < 0) q = 0;
    if (q == 0) {
      _quantidades.remove(p.id);
      _produtosCarrinho.remove(p.id);
    } else {
      _quantidades[p.id!] = q;
      _produtosCarrinho[p.id!] = p;
    }
    erroGeral = null;
    notifyListeners();
  }

  void aumentar(Produto p) => definirQuantidade(p, quantidadeDe(p.id!) + 1);
  void diminuir(Produto p) => definirQuantidade(p, quantidadeDe(p.id!) - 1);

  void escolherPagamento(String forma) {
    if (!formasPagamento.contains(forma)) return;
    formaPagamento = forma;
    notifyListeners();
  }

  void escolherCliente(Cliente? c) {
    cliente = c;
    notifyListeners();
  }

  List<Produto> get itensCarrinho => _produtosCarrinho.values.toList();

  /// Total calculado pelo sistema (nunca digitado).
  int get total => _produtosCarrinho.values
      .fold(0, (s, p) => s + p.precoVenda * quantidadeDe(p.id!));

  bool get temErroEstoque =>
      _produtosCarrinho.keys.any((id) => erroDoItem(id) != null);

  bool get podeFinalizar =>
      _quantidades.isNotEmpty &&
      formaPagamento != null &&
      !temErroEstoque &&
      !salvando;

  /// Grava a venda. Retorna a venda registrada ou null (com erroGeral preenchido).
  Future<Venda?> finalizar() async {
    sessao.exigirAtiva();
    if (_quantidades.isEmpty) {
      erroGeral = 'Adicione pelo menos um produto à venda.';
      notifyListeners();
      return null;
    }
    if (formaPagamento == null) {
      erroGeral = 'Escolha a forma de pagamento.';
      notifyListeners();
      return null;
    }
    if (temErroEstoque) {
      erroGeral = 'Corrija a quantidade para finalizar.';
      notifyListeners();
      return null;
    }

    salvando = true;
    notifyListeners();
    try {
      final itens = _produtosCarrinho.values
          .map((p) => ItemVenda(
                idProduto: p.id!,
                nomeProduto: p.nome,
                quantidade: quantidadeDe(p.id!),
                precoUnitario: p.precoVenda,
                custoUnitario: p.precoCusto,
              ))
          .toList();
      final venda = await vendas.registrar(
          itens: itens,
          formaPagamento: formaPagamento!,
          agora: agora(),
          idCliente: cliente?.id,
          nomeCliente: cliente?.nome);
      limpar();
      return venda;
    } on EstoqueInsuficienteException catch (e) {
      erroGeral = e.toString();
      return null;
    } catch (_) {
      // Mensagem amigável, sem detalhes técnicos (OWASP A05).
      erroGeral = 'Não foi possível salvar a venda. Tente novamente.';
      return null;
    } finally {
      salvando = false;
      notifyListeners();
    }
  }

  void limpar() {
    _quantidades.clear();
    _produtosCarrinho.clear();
    formaPagamento = null;
    cliente = null;
    erroGeral = null;
    notifyListeners();
  }
}
