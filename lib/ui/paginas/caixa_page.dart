import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/operacoes.dart';
import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../services/sessao.dart';
import '../../utils/formatters.dart';
import '../seletores.dart';
import '../tema.dart';
import '../widgets.dart';

/// Caixa: PDV (vender), caixa do dia (abertura, sangria, fechamento cego),
/// livro caixa (entradas e saídas como na planilha), retiradas e vendas.
class CaixaPage extends StatelessWidget {
  const CaixaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = context.watch<Loja>().sessao.pode('caixa', editar);
    return Abas(
      cabecalho: const CabecalhoPagina('Caixa', subtitulo: 'Vendas, caixa do dia, livro caixa e retiradas'),
      abas: [
        if (pode) ('Vender', Icons.shopping_cart_outlined, const _Pdv()),
        if (pode) ('Caixa do dia', Icons.point_of_sale, const _CaixaDoDia()),
        ('Livro caixa', Icons.menu_book_outlined, const LivroCaixa()),
        ('Vendas', Icons.receipt_long, const _Vendas()),
        if (pode) ('Retirada (pró-labore)', Icons.shopping_basket_outlined, const _Retirada()),
      ],
    );
  }
}

// =================================================================== PDV
class _ItemCarrinho {
  final Produto? produto;
  final String descricao;
  final String formaVenda;
  double quantidade;
  int preco;
  _ItemCarrinho({this.produto, required this.descricao, required this.formaVenda, required this.quantidade, required this.preco});
  int get subtotal => (quantidade * preco).round();
  ItemVenda paraVenda() => ItemVenda(
        idProduto: produto?.id,
        descricao: descricao,
        formaVenda: formaVenda,
        quantidade: quantidade,
        precoUnitario: preco,
        custoUnitario: produto?.precoCusto ?? 0,
      );
}

class _Pdv extends StatefulWidget {
  const _Pdv();
  @override
  State<_Pdv> createState() => _PdvState();
}

class _PdvState extends State<_Pdv> {
  final List<_ItemCarrinho> _carrinho = [];
  String _busca = '';
  String? _departamento;
  int? _vendedor;
  final _buscaCtrl = TextEditingController();
  String _forma = 'dinheiro';
  String _status = 'finalizado';
  Cliente? _cliente;
  final _clienteLivre = TextEditingController();
  final _desconto = TextEditingController();
  final _recebido = TextEditingController();
  final _obs = TextEditingController();
  DateTime? _vencimento;
  final Map<String, TextEditingController> _partes = {for (final f in formasParteMisto) f: TextEditingController()};

  int get _bruto => _carrinho.fold(0, (s, i) => s + i.subtotal);
  int get _descontoC => Fmt.centavosDeTexto(_desconto.text) ?? 0;
  int get _total => (_bruto - _descontoC).clamp(0, 1 << 40);

  Future<void> _adicionar(Produto p) async {
    if (p.granel) {
      final kg = await _pedirKg(p);
      if (kg == null || kg <= 0) return;
      setState(() => _carrinho.add(_ItemCarrinho(produto: p, descricao: p.nome, formaVenda: p.formaVenda, quantidade: kg, preco: p.precoVenda)));
    } else {
      final existente = _carrinho.where((i) => i.produto?.id == p.id).firstOrNull;
      setState(() {
        if (existente != null) {
          existente.quantidade += 1;
        } else {
          _carrinho.add(_ItemCarrinho(produto: p, descricao: p.nome, formaVenda: p.formaVenda, quantidade: 1, preco: p.precoVenda));
        }
      });
    }
    _buscaCtrl.clear();
    setState(() => _busca = '');
  }

  Future<double?> _pedirKg(Produto p) async {
    final kg = TextEditingController();
    final valor = TextEditingController();
    return showDialog<double>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(p.nome),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${Fmt.moeda(p.precoVenda)} por kg · estoque ${Fmt.qtd(p.quantidade)} kg'),
            const SizedBox(height: 12),
            TextField(
              controller: kg,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Peso', suffixText: 'kg'),
              onChanged: (v) {
                final q = Fmt.numeroDeTexto(v);
                valor.text = q == null ? '' : ((q * p.precoVenda) / 100).toStringAsFixed(2).replaceAll('.', ',');
              },
            ),
            const SizedBox(height: 8),
            const Text('ou'),
            const SizedBox(height: 8),
            TextField(
              controller: valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Valor em reais', prefixText: 'R\$ ', helperText: 'Ex.: "me dá R\$ 10 de ração"'),
              onChanged: (v) {
                final c = Fmt.centavosDeTexto(v);
                kg.text = (c == null || p.precoVenda == 0) ? '' : (c / p.precoVenda).toStringAsFixed(3).replaceAll('.', ',');
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, Fmt.numeroDeTexto(kg.text)), child: const Text('Adicionar')),
          ],
        ),
      ),
    );
  }

  Future<void> _avulso() async {
    final desc = TextEditingController();
    final valor = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Item avulso (mercadorias diversas)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: desc, autofocus: true, decoration: const InputDecoration(labelText: 'Descrição')),
          const SizedBox(height: 12),
          CampoMoeda(valor, 'Valor'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Adicionar')),
        ],
      ),
    );
    final v = Fmt.centavosDeTexto(valor.text) ?? 0;
    if (ok == true && desc.text.trim().isNotEmpty && v > 0) {
      setState(() => _carrinho.add(_ItemCarrinho(descricao: desc.text.trim(), formaVenda: 'diversos', quantidade: 1, preco: v)));
    }
  }

  Future<void> _finalizar() async {
    final loja = context.read<Loja>();
    final misto = _forma == 'misto';
    final partes = [
      for (final e in _partes.entries)
        if ((Fmt.centavosDeTexto(e.value.text) ?? 0) > 0) ParteMisto(e.key, Fmt.centavosDeTexto(e.value.text)!),
    ];
    Venda? venda;
    final ok = await executar(context, () async {
      venda = await loja.vendas.registrar(
        itens: [for (final i in _carrinho) i.paraVenda()],
        formaPagamento: _forma,
        statusPagamento: _status,
        desconto: _descontoC,
        idCliente: _cliente?.id,
        nomeCliente: _cliente?.nome,
        nomeClienteLivre: _cliente == null && _clienteLivre.text.trim().isNotEmpty ? _clienteLivre.text.trim() : null,
        partesMisto: misto ? partes : const [],
        vencimentoReceber: _vencimento,
        idVendedor: _vendedor,
        observacao: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
      );
    });
    if (!ok || !mounted) return;
    String? nomeVendedor;
    if (_vendedor != null) nomeVendedor = (await loja.auth.buscar(_vendedor!))?.nome;
    if (!mounted) return;
    final troco = _forma == 'dinheiro' ? (Fmt.centavosDeTexto(_recebido.text) ?? 0) - _total : 0;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Cores.verde, size: 48),
        title: Text('Venda #${venda!.id} registrada'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          LinhaValor('Total', Fmt.moeda(venda!.valorTotal), destaque: true),
          LinhaValor('Pagamento', rotulo(formasPagamentoVenda, venda!.formaPagamento)),
          LinhaValor('Status', rotulo(statusPagamento, venda!.statusPagamento)),
          LinhaValor('Vendedor', nomeVendedor ?? loja.sessao.usuario?.nome ?? ''),
          if (troco > 0) LinhaValor('Troco', Fmt.moeda(troco), destaque: true, cor: Cores.azul),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Nova venda'))],
      ),
    );
    setState(() {
      _carrinho.clear();
      _cliente = null;
      _clienteLivre.clear();
      _desconto.clear();
      _recebido.clear();
      _obs.clear();
      _vencimento = null;
      _forma = 'dinheiro';
      _status = 'finalizado';
      for (final c in _partes.values) {
        c.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<Map<String, Object?>?>(
      chave: loja.versao,
      carregar: loja.caixa.sessaoAberta,
      construir: (context, caixa) {
        if (caixa == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_clock, size: 56, color: Cores.textoSec),
                const SizedBox(height: 10),
                const Text('Seu caixa está fechado', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Text('Abra o caixa informando o fundo de troco para começar a vender.', textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton.icon(icon: const Icon(Icons.lock_open), label: const Text('Abrir caixa'), onPressed: () => abrirCaixa(context)),
              ]),
            ),
          );
        }
        return LayoutBuilder(builder: (context, c) {
          final largo = c.maxWidth >= 980;
          final produtos = _produtos(loja);
          final resumo = _resumo(loja);
          if (largo) {
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 5, child: produtos),
              const VerticalDivider(width: 1),
              Expanded(flex: 4, child: resumo),
            ]);
          }
          return ListView(padding: EdgeInsets.zero, children: [SizedBox(height: 420, child: produtos), const Divider(height: 1), resumo]);
        });
      },
    );
  }

  Widget _produtos(Loja loja) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _buscaCtrl,
              decoration: const InputDecoration(labelText: 'Buscar produto ou código de barras', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => _busca = v),
              onSubmitted: (v) async {
                final p = await loja.produtos.porCodigoBarras(v);
                if (p != null) await _adicionar(p);
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(tooltip: 'Item avulso', onPressed: _avulso, icon: const Icon(Icons.playlist_add)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: FiltroDepartamentos(valor: _departamento, aoMudar: (v) => setState(() => _departamento = v)),
      ),
      Expanded(
        child: Dados<List<Produto>>(
          chave: (loja.versao, _busca, _departamento),
          carregar: () => loja.produtos.listar(texto: _busca, departamento: _departamento, limite: 200),
          construir: (context, l) => l.isEmpty
              ? const Vazio('Nenhum produto. Cadastre em Cadastrar produtos ou use "Item avulso".')
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190, mainAxisExtent: 168, crossAxisSpacing: 8, mainAxisSpacing: 8),
                  itemCount: l.length,
                  itemBuilder: (context, i) {
                    final p = l[i];
                    final semEstoque = p.quantidade <= 0;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: semEstoque ? null : () => _adicionar(p),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Center(child: Miniatura(p.foto, tamanho: 64)),
                            const SizedBox(height: 6),
                            Text(p.nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            const Spacer(),
                            Text('${Fmt.moeda(p.precoVenda)}${p.granel ? '/kg' : ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: Cores.verde)),
                            Text(semEstoque ? 'Sem estoque' : '${Fmt.qtd(p.quantidade)} ${p.granel ? 'kg' : 'un'} · ${rotulo(formasVenda, p.formaVenda)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: semEstoque ? Cores.perigo : Cores.textoSec)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }

  Widget _resumo(Loja loja) {
    final misto = _forma == 'misto';
    final somaPartes = _partes.values.fold<int>(0, (s, c) => s + (Fmt.centavosDeTexto(c.text) ?? 0));
    final troco = (Fmt.centavosDeTexto(_recebido.text) ?? 0) - _total;
    return ListView(
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        _Vendedor(valor: _vendedor, aoMudar: (v) => setState(() => _vendedor = v)),
        const SizedBox(height: 10),
        Row(children: [
          const Expanded(child: Text('Itens da venda', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          if (_carrinho.isNotEmpty) TextButton(onPressed: () => setState(_carrinho.clear), child: const Text('Limpar')),
        ]),
        if (_carrinho.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Toque nos produtos para adicionar.', style: TextStyle(color: Cores.textoSec))),
        for (final i in _carrinho)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.descricao, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${Fmt.qtd(i.quantidade)} ${i.formaVenda == 'granel' ? 'kg' : 'un'} × ${Fmt.moeda(i.preco)}',
                        style: const TextStyle(fontSize: 12.5, color: Cores.textoSec)),
                  ]),
                ),
                if (i.formaVenda != 'granel') ...[
                  IconButton(
                    tooltip: 'Diminuir',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => setState(() => i.quantidade <= 1 ? _carrinho.remove(i) : i.quantidade -= 1),
                  ),
                  IconButton(tooltip: 'Aumentar', icon: const Icon(Icons.add_circle_outline), onPressed: () => setState(() => i.quantidade += 1)),
                ] else
                  IconButton(tooltip: 'Remover', icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _carrinho.remove(i))),
                SizedBox(width: 84, child: Text(Fmt.moeda(i.subtotal), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        const Divider(height: 24),
        LinhaValor('Subtotal', Fmt.moeda(_bruto)),
        CampoMoeda(_desconto, 'Desconto', obrigatorio: false, aoMudar: (_) => setState(() {})),
        const SizedBox(height: 6),
        LinhaValor('Total', Fmt.moeda(_total), destaque: true),
        const SizedBox(height: 12),
        const Text('Pagamento', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final f in formasPagamentoVenda.entries.where((e) => e.key != 'nao_informado'))
            ChoiceChip(
              label: Text(f.value),
              selected: _forma == f.key,
              onSelected: (_) => setState(() {
                _forma = f.key;
                _status = VendaService.statusPadrao(f.key);
              }),
            ),
        ]),
        if (misto) ...[
          const SizedBox(height: 8),
          for (final f in formasParteMisto)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: CampoMoeda(_partes[f]!, rotulo(formasPagamentoVenda, f), obrigatorio: false, aoMudar: (_) => setState(() {})),
            ),
          Text('Soma: ${Fmt.moeda(somaPartes)} de ${Fmt.moeda(_total)}${somaPartes == _total ? ' ✓' : ''}',
              style: TextStyle(fontWeight: FontWeight.w700, color: somaPartes == _total ? Cores.verde : Cores.alerta)),
        ],
        if (_forma == 'dinheiro') ...[
          const SizedBox(height: 8),
          CampoMoeda(_recebido, 'Valor recebido (para troco)', obrigatorio: false, aoMudar: (_) => setState(() {})),
          if (troco > 0) LinhaValor('Troco', Fmt.moeda(troco), destaque: true, cor: Cores.azul),
        ],
        const SizedBox(height: 12),
        Escolha(rotulo: 'Status do pagamento', valor: _status, opcoes: statusPagamento, aoMudar: (v) => setState(() => _status = v ?? _status)),
        if (_status != 'finalizado') ...[
          const SizedBox(height: 8),
          CampoData(rotulo: 'Vencimento (quando vai pagar)', valor: _vencimento, aoMudar: (d) => setState(() => _vencimento = d)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _cliente == null
                ? TextField(
                    controller: _clienteLivre,
                    decoration: InputDecoration(
                        labelText: _status == 'em_debito' ? 'Cliente (obrigatório no fiado)' : 'Cliente (opcional)',
                        helperText: 'Digite um nome ou escolha um cadastrado'),
                  )
                : InputDecorator(
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    child: Row(children: [
                      Expanded(child: Text(_cliente!.nome)),
                      InkWell(onTap: () => setState(() => _cliente = null), child: const Icon(Icons.close, size: 18)),
                    ]),
                  ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Escolher cliente cadastrado',
            icon: const Icon(Icons.person_search),
            onPressed: () async {
              final c = await escolherCliente(context);
              if (c != null) setState(() => _cliente = c);
            },
          ),
        ]),
        const SizedBox(height: 8),
        TextField(controller: _obs, maxLength: 120, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
        FilledButton.icon(
          onPressed: _carrinho.isEmpty ? null : _finalizar,
          icon: const Icon(Icons.check),
          label: Text('Finalizar venda · ${Fmt.moeda(_total)}'),
        ),
      ],
    );
  }
}

/// Identificação do vendedor na venda. O master pode escolher outro
/// vendedor ativo (computador compartilhado no balcão).
class _Vendedor extends StatelessWidget {
  final int? valor;
  final ValueChanged<int?> aoMudar;
  const _Vendedor({required this.valor, required this.aoMudar});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final eu = loja.sessao.usuario;
    if (!loja.sessao.master) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Cores.okFundo, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Miniatura(eu?.foto, icone: Icons.person, tamanho: 32, redonda: true),
          const SizedBox(width: 8),
          Expanded(child: Text('Vendedor: ${eu?.nome ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
      );
    }
    return Dados<List<Usuario>>(
      chave: loja.versao,
      carregar: loja.auth.listar,
      construir: (context, us) => Escolha(
        rotulo: 'Vendedor',
        valor: '${valor ?? loja.sessao.idUsuario}',
        opcoes: {
          for (final u in us.where((u) => u.ativo && (Permissoes.doPerfil(u.perfil, u.permissoes)['caixa'] ?? 0) >= editar))
            '${u.id}': '${u.nome} (${u.rotuloPerfil})',
        },
        aoMudar: (v) => aoMudar(v == null || int.parse(v) == loja.sessao.idUsuario ? null : int.parse(v)),
      ),
    );
  }
}

Future<void> abrirCaixa(BuildContext context) async {
  final loja = context.read<Loja>();
  final fundo = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Abrir caixa'),
      content: CampoMoeda(fundo, 'Fundo de troco (dinheiro na gaveta)', obrigatorio: false),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Abrir')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await executar(context, () => loja.caixa.abrir(Fmt.centavosDeTexto(fundo.text) ?? 0), sucesso: 'Caixa aberto.');
}

// ========================================================== CAIXA DO DIA
class _DadosCaixa {
  final Map<String, Object?>? sessao;
  final Map<String, int>? resumo;
  final Map<String, int>? vendas;
  final List<Map<String, Object?>> sangrias;
  final List<Map<String, Object?>> historico;
  const _DadosCaixa(this.sessao, this.resumo, this.vendas, this.sangrias, this.historico);
}

/// Formas mostradas no resumo do caixa (pedido do cliente: dinheiro, Pix,
/// cartão débito, cartão crédito e Ag. pagamento, mais o total do dia).
const _formasResumo = ['dinheiro', 'pix', 'debito', 'credito', 'credito_parcelado', 'ag_pagamento'];

class _CaixaDoDia extends StatelessWidget {
  const _CaixaDoDia();

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<_DadosCaixa>(
      chave: loja.versao,
      carregar: () async {
        final s = await loja.caixa.sessaoAberta();
        final id = s?['id_caixa'] as int?;
        return _DadosCaixa(
          s,
          id == null ? null : await loja.caixa.resumoSessao(id),
          id == null ? null : await loja.caixa.vendasPorForma(id),
          await loja.caixa.sangrias(idCaixa: id, limite: id == null ? 30 : 200),
          await loja.caixa.historicoSessoes(limite: 30),
        );
      },
      construir: (context, d) {
        final s = d.sessao, r = d.resumo, v = d.vendas;
        return Rolavel(children: [
          if (s == null)
            Secao(
              titulo: 'Caixa fechado',
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(icon: const Icon(Icons.lock_open), label: const Text('Abrir caixa'), onPressed: () => abrirCaixa(context)),
              ),
            )
          else ...[
            Secao(
              titulo: 'Caixa aberto desde ${Fmt.dataHora(DateTime.parse(s['abertura'] as String))}',
              child: Column(children: [
                Grade(larguraMinima: 170, children: [
                  Kpi(rotulo: 'Venda total do caixa', valor: Fmt.moeda(v!['total'] ?? 0), icone: Icons.shopping_bag_outlined,
                      detalhe: '${r!['vendas_qtd'] ?? 0} vendas'),
                  Kpi(rotulo: 'Fundo de troco', valor: Fmt.moeda(r['inicial'] ?? 0), icone: Icons.savings_outlined, cor: Cores.azul),
                  Kpi(rotulo: 'Esperado em dinheiro na gaveta', valor: Fmt.moeda(r['esperado_dinheiro'] ?? 0), icone: Icons.payments_outlined,
                      cor: Cores.serie[2]),
                ]),
                const SizedBox(height: 12),
                ResumoFormas(vendas: v),
                const SizedBox(height: 8),
                if ((r['suprimentos'] ?? 0) > 0) LinhaValor('Suprimentos e devoluções', Fmt.moeda(r['suprimentos']!)),
                if ((r['sangrias'] ?? 0) > 0) LinhaValor('Sangrias', '− ${Fmt.moeda(r['sangrias']!)}', cor: Cores.perigo),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(icon: const Icon(Icons.south_west), label: const Text('Sangria'), onPressed: () => _movimento(context, true)),
                  OutlinedButton.icon(icon: const Icon(Icons.north_east), label: const Text('Suprimento'), onPressed: () => _movimento(context, false)),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Cores.azul),
                    icon: const Icon(Icons.lock),
                    label: const Text('Fechar caixa'),
                    onPressed: () => _fechar(context, v),
                  ),
                ]),
              ]),
            ),
          ],
          Secao(
            titulo: s == null ? 'Últimas sangrias' : 'Sangrias deste caixa',
            ajuda: 'Valor, motivo, data e hora, e se o dinheiro retirado voltou para o caixa.',
            child: d.sangrias.isEmpty
                ? const Vazio('Nenhuma sangria registrada.', icone: Icons.south_west)
                : Column(children: [
                    for (final g in d.sangrias)
                      Builder(builder: (_) {
                        final valor = g['valor'] as int, dev = g['devolvido'] as int;
                        final pendente = valor - dev;
                        final situacao = dev == 0 ? 'Não devolvido' : pendente == 0 ? 'Devolvido' : 'Devolvido em parte';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(Icons.south_west, color: Cores.perigo),
                            title: Text('${Fmt.moeda(valor)} · ${(g['descricao'] as String).replaceFirst('Sangria: ', '')}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text([
                              Fmt.dataHora(DateTime.parse(g['data_hora'] as String)),
                              if (g['usuario'] != null) 'por ${g['usuario']}',
                              if (dev > 0) 'devolvido ${Fmt.moeda(dev)} em ${Fmt.dataHora(DateTime.parse(g['devolvido_em'] as String))}',
                            ].join(' · ')),
                            trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                              Selo(situacao, tipo: pendente == 0 ? 'ok' : dev == 0 ? 'perigo' : 'atencao'),
                              if (pendente > 0 && s != null && loja.sessao.pode('caixa', editar))
                                IconButton(
                                  tooltip: 'Registrar devolução ao caixa',
                                  icon: const Icon(Icons.undo, color: Cores.verde),
                                  onPressed: () => _devolver(context, g['id_movimento'] as int, pendente),
                                ),
                            ]),
                          ),
                        );
                      }),
                  ]),
          ),
          Secao(
            titulo: 'Histórico de caixas',
            child: Tabela(
              colunas: const ['Abertura', 'Fechamento (data e hora)', 'Operador', 'Fundo', 'Esperado', 'Contado', 'Diferença'],
              numericas: const {3, 4, 5, 6},
              linhas: [
                for (final h in d.historico)
                  [
                    Text(Fmt.dataHora(DateTime.parse(h['abertura'] as String))),
                    Text(h['fechamento'] == null ? 'Aberto' : Fmt.dataHora(DateTime.parse(h['fechamento'] as String))),
                    Text('${h['usuario'] ?? '—'}'),
                    Text(Fmt.moeda(h['valor_inicial'] as num)),
                    Text(h['valor_esperado'] == null ? '—' : Fmt.moeda(h['valor_esperado'] as num)),
                    Text(h['valor_contado'] == null ? '—' : Fmt.moeda(h['valor_contado'] as num)),
                    h['diferenca'] == null
                        ? const Text('—')
                        : Text(Fmt.moeda(h['diferenca'] as num),
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: (h['diferenca'] as num) == 0 ? Cores.verde : (h['diferenca'] as num) < 0 ? Cores.perigo : Cores.azul)),
                  ],
              ],
            ),
          ),
        ]);
      },
    );
  }

  Future<void> _devolver(BuildContext context, int id, int pendente) async {
    final loja = context.read<Loja>();
    final valor = TextEditingController(text: (pendente / 100).toStringAsFixed(2).replaceAll('.', ','));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Devolução de sangria'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Valor pendente: ${Fmt.moeda(pendente)}'),
          const SizedBox(height: 12),
          CampoMoeda(valor, 'Valor devolvido ao caixa'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar devolução')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await executar(context, () => loja.caixa.devolverSangria(id, valor: Fmt.centavosDeTexto(valor.text)), sucesso: 'Devolução registrada.');
  }

  Future<void> _movimento(BuildContext context, bool sangria) async {
    final loja = context.read<Loja>();
    final valor = TextEditingController();
    final motivo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(sangria ? 'Sangria (retirar dinheiro da gaveta)' : 'Suprimento (colocar dinheiro na gaveta)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CampoMoeda(valor, 'Valor'),
          const SizedBox(height: 12),
          TextField(controller: motivo, maxLength: 120, decoration: const InputDecoration(labelText: 'Motivo')),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Data e hora: ${Fmt.dataHora(loja.agora())}', style: const TextStyle(color: Cores.textoSec, fontSize: 12.5)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await executar(context,
        () => loja.caixa.sangriaOuSuprimento(sangria: sangria, valor: Fmt.centavosDeTexto(valor.text) ?? 0, motivo: motivo.text),
        sucesso: sangria ? 'Sangria registrada.' : 'Suprimento registrado.');
  }

  Future<void> _fechar(BuildContext context, Map<String, int> vendas) async {
    final loja = context.read<Loja>();
    final contado = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Fechar caixa'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('O que entrou neste caixa:', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              ResumoFormas(vendas: vendas),
              const Divider(height: 24),
              const Text('Conte o dinheiro da gaveta e informe o valor. O sistema compara com o esperado depois de fechar.'),
              const SizedBox(height: 12),
              CampoMoeda(contado, 'Dinheiro contado'),
              const SizedBox(height: 6),
              Text('Fechamento em ${Fmt.dataHora(loja.agora())}', style: const TextStyle(color: Cores.textoSec, fontSize: 12.5)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Fechar caixa')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Map<String, int>? r;
    final feito = await executar(context, () async => r = await loja.caixa.fechar(Fmt.centavosDeTexto(contado.text) ?? 0));
    if (!feito || !context.mounted || r == null) return;
    final fechamento = loja.agora();
    final dif = r!['diferenca']!;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Caixa fechado'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LinhaValor('Data e hora do fechamento', Fmt.dataHora(fechamento), destaque: true),
              const Divider(),
              ResumoFormas(vendas: vendas),
              const Divider(),
              LinhaValor('Esperado em dinheiro', Fmt.moeda(r!['esperado_dinheiro']!)),
              LinhaValor('Contado', Fmt.moeda(r!['contado']!)),
              LinhaValor(dif == 0 ? 'Sem diferença' : dif < 0 ? 'Falta' : 'Sobra', Fmt.moeda(dif.abs()),
                  destaque: true, cor: dif == 0 ? Cores.verde : dif < 0 ? Cores.perigo : Cores.azul),
            ]),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  }
}

/// Resumo por forma de pagamento e a venda total do dia (todas somadas).
class ResumoFormas extends StatelessWidget {
  final Map<String, int> vendas;
  const ResumoFormas({super.key, required this.vendas});

  @override
  Widget build(BuildContext context) {
    final misto = vendas.entries.where((e) => !_formasResumo.contains(e.key) && e.key != 'total' && e.value > 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final f in _formasResumo)
        LinhaValor(rotulo(formasPagamentoVenda, f), Fmt.moeda(vendas[f] ?? 0),
            cor: f == 'ag_pagamento' && (vendas[f] ?? 0) > 0 ? Cores.laranjaForte : null),
      for (final e in misto) LinhaValor(rotulo(formasPagamentoVenda, e.key), Fmt.moeda(e.value)),
      const Divider(height: 14),
      LinhaValor('VENDA TOTAL DO DIA', Fmt.moeda(vendas['total'] ?? 0), destaque: true, cor: Cores.verdeForte),
      if ((vendas['ag_pagamento'] ?? 0) > 0)
        Text('Recebido agora (sem Ag. pagamento): ${Fmt.moeda((vendas['total'] ?? 0) - (vendas['ag_pagamento'] ?? 0))}',
            textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, color: Cores.textoSec)),
    ]);
  }
}

// ============================================================ LIVRO CAIXA
/// Livro caixa no formato da planilha: entradas e saídas do período,
/// com forma de pagamento, status, destino e descrição.
class LivroCaixa extends StatefulWidget {
  final String modulo;
  const LivroCaixa({super.key, this.modulo = 'caixa'});
  @override
  State<LivroCaixa> createState() => _LivroCaixaState();
}

class _LivroCaixaState extends State<LivroCaixa> {
  late Periodo _periodo;
  String? _tipo;
  String _texto = '';

  @override
  void initState() {
    super.initState();
    final h = context.read<Loja>().agora();
    _periodo = Periodo.mes(h.year, h.month);
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode(widget.modulo, editar);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SeletorPeriodo(periodo: _periodo, hoje: loja.agora(), historico: loja.relatorios.historicoCompleto, aoMudar: (p) => setState(() => _periodo = p)),
          for (final (k, t) in const [(null, 'Tudo'), ('entrada', 'Entradas'), ('saida', 'Saídas')])
            ChoiceChip(label: Text(t), selected: _tipo == k, onSelected: (_) => setState(() => _tipo = k)),
          SizedBox(
            width: 240,
            child: TextField(
              decoration: const InputDecoration(labelText: 'Buscar descrição ou cliente', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => _texto = v),
            ),
          ),
          if (pode) ...[
            FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Cores.perigo),
                icon: const Icon(Icons.remove),
                label: const Text('Nova saída'),
                onPressed: () => abrirFormulario(context, titulo: 'Nova saída', corpo: (c) => FormSaida(origem: widget.modulo == 'caixa' ? 'app' : 'financeiro'))),
            if (widget.modulo == 'caixa')
              OutlinedButton.icon(icon: const Icon(Icons.add), label: const Text('Entrada avulsa'), onPressed: () => _entradaAvulsa(context)),
          ],
        ]),
      ),
      Expanded(
        child: Dados<List<Map<String, Object?>>>(
          chave: (loja.versao, _periodo.inicio, _periodo.fim, _tipo, _texto),
          carregar: () => loja.caixa.livro(_periodo, tipo: _tipo, texto: _texto),
          construir: (context, l) {
            final ent = l.where((m) => m['tipo'] == 'entrada').fold<int>(0, (s, m) => s + (m['valor'] as int));
            final sai = l
                .where((m) => m['tipo'] == 'saida' && m['forma_pagamento'] != 'caixa_estoque')
                .fold<int>(0, (s, m) => s + (m['valor'] as int));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Grade(larguraMinima: 180, children: [
                Kpi(rotulo: 'Entradas', valor: Fmt.moeda(ent), icone: Icons.call_received),
                Kpi(rotulo: 'Saídas', valor: Fmt.moeda(sai), icone: Icons.call_made, cor: Cores.perigo),
                Kpi(rotulo: 'Saldo', valor: Fmt.moeda(ent - sai), icone: Icons.account_balance_wallet_outlined, cor: ent - sai >= 0 ? Cores.azul : Cores.perigo),
                Kpi(rotulo: 'Lançamentos', valor: '${l.length}', icone: Icons.list_alt, cor: Cores.serie[5]),
              ]),
              const SizedBox(height: 12),
              Card(
                child: Tabela(
                  colunas: const ['Data', 'Hora', 'Cliente / fornecedor', 'Descrição', 'Tipo', 'Entrada', 'Pagamento', 'Status', 'Saída', 'Destino', 'Forma de pgt'],
                  numericas: const {5, 8},
                  linhas: [
                    for (final m in l)
                      () {
                        final e = m['tipo'] == 'entrada';
                        final dt = DateTime.parse(m['data_hora'] as String);
                        final tipos = (m['formas_venda'] as String?)?.split(',').map((f) => rotulo(formasVenda, f)).join(', ');
                        return <Widget>[
                          Text(Fmt.data(dt)),
                          Text(Fmt.hora(dt)),
                          Text('${m['nome_cliente'] ?? m['fornecedor'] ?? ''}', overflow: TextOverflow.ellipsis),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text('${m['produtos'] ?? m['descricao']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          ),
                          Text(tipos ?? ''),
                          Text(e ? Fmt.moeda(m['valor'] as int) : '', style: const TextStyle(color: Cores.verde, fontWeight: FontWeight.w700)),
                          Text(e ? rotulo(formasPagamentoVenda, m['forma_pagamento'] as String) : ''),
                          m['status_pagamento'] == null
                              ? const Text('')
                              : Selo(rotulo(statusPagamento, m['status_pagamento'] as String),
                                  tipo: Selo.tipoDaSituacao(rotulo(statusPagamento, m['status_pagamento'] as String))),
                          Text(e ? '' : '− ${Fmt.moeda(m['valor'] as int)}', style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w700)),
                          Text(e ? '' : rotulo({...destinosSaida, ...destinosInternos}, m['destino'] as String?)),
                          Text(e ? '' : rotulo(formasPagamentoSaida, m['forma_pagamento'] as String)),
                        ];
                      }(),
                  ],
                ),
              ),
            ]);
          },
        ),
      ),
    ]);
  }

  Future<void> _entradaAvulsa(BuildContext context) async {
    final loja = context.read<Loja>();
    final valor = TextEditingController();
    final desc = TextEditingController();
    var forma = 'dinheiro';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Entrada avulsa (não é venda)'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            CampoMoeda(valor, 'Valor'),
            const SizedBox(height: 12),
            Escolha(
                rotulo: 'Forma',
                valor: forma,
                opcoes: Map.fromEntries(formasPagamentoVenda.entries.where((e) => formasParteMisto.contains(e.key))),
                aoMudar: (v) => set(() => forma = v ?? forma)),
            const SizedBox(height: 12),
            TextField(controller: desc, maxLength: 120, decoration: const InputDecoration(labelText: 'Descrição')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await executar(context,
        () => loja.caixa.lancarEntrada(valor: Fmt.centavosDeTexto(valor.text) ?? 0, formaPagamento: forma, descricao: desc.text),
        sucesso: 'Entrada registrada.');
  }
}

/// Formulário de saída (coluna SAÍDA da planilha): destino, forma e descrição.
class FormSaida extends StatefulWidget {
  final String origem;
  final String? destinoInicial;
  const FormSaida({super.key, this.origem = 'app', this.destinoInicial});
  @override
  State<FormSaida> createState() => _FormSaidaState();
}

class _FormSaidaState extends State<FormSaida> {
  final _form = GlobalKey<FormState>();
  final _valor = TextEditingController();
  final _desc = TextEditingController();
  late String? _destino = widget.destinoInicial;
  String _forma = 'dinheiro';
  int? _fornecedor;
  DateTime _data = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        CampoMoeda(_valor, 'Valor da saída'),
        const SizedBox(height: 12),
        Escolha(
            rotulo: 'Destino',
            valor: _destino,
            opcoes: Map.fromEntries(destinosSaida.entries.where((e) => e.key != 'caixa_estoque')),
            aoMudar: (v) => setState(() => _destino = v)),
        const SizedBox(height: 12),
        Escolha(
            rotulo: 'Forma de pagamento',
            valor: _forma,
            opcoes: Map.fromEntries(formasPagamentoSaida.entries.where((e) => !['caixa_estoque', 'nao_informado'].contains(e.key))),
            aoMudar: (v) => setState(() => _forma = v ?? _forma)),
        if (_destino == 'fornecedor') ...[
          const SizedBox(height: 12),
          Dados<List<Fornecedor>>(
            chave: loja.versao,
            carregar: () => loja.fornecedores.listar(),
            construir: (context, l) => Escolha(
              rotulo: 'Fornecedor',
              valor: _fornecedor?.toString(),
              opcoes: {for (final f in l) '${f.id}': f.exibicao},
              permitirVazio: true,
              textoVazio: 'Não informado',
              aoMudar: (v) => setState(() => _fornecedor = v == null ? null : int.parse(v)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextFormField(
          controller: _desc,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Descrição', helperText: 'Ex.: conta de luz, salário, DAS do MEI'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Informe a descrição' : null,
        ),
        if (widget.origem != 'app') ...[
          const SizedBox(height: 4),
          CampoData(rotulo: 'Data', valor: _data, permitirLimpar: false, aoMudar: (d) => setState(() => _data = d ?? _data)),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.check),
          label: const Text('Registrar saída'),
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            if (_destino == null) {
              mostrarMensagem(context, 'Escolha o destino da saída.', erro: true);
              return;
            }
            final hoje = loja.agora();
            final quando = widget.origem == 'app'
                ? null
                : DateTime(_data.year, _data.month, _data.day, hoje.hour, hoje.minute);
            final ok = await executar(
              context,
              () => loja.caixa.lancarSaida(
                valor: Fmt.centavosDeTexto(_valor.text) ?? 0,
                destino: _destino!,
                formaPagamento: _forma,
                descricao: _desc.text,
                idFornecedor: _destino == 'fornecedor' ? _fornecedor : null,
                quando: quando,
                modulo: widget.origem == 'app' ? 'caixa' : 'financeiro',
              ),
              sucesso: 'Saída registrada.',
            );
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

// ================================================================= VENDAS
class _Vendas extends StatefulWidget {
  const _Vendas();
  @override
  State<_Vendas> createState() => _VendasState();
}

class _VendasState extends State<_Vendas> {
  late Periodo _periodo = Periodo.dia(context.read<Loja>().agora());
  String _texto = '';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SeletorPeriodo(periodo: _periodo, hoje: loja.agora(), historico: loja.relatorios.historicoCompleto, aoMudar: (p) => setState(() => _periodo = p)),
          SizedBox(
            width: 260,
            child: TextField(
              decoration: const InputDecoration(labelText: 'Buscar cliente ou produto', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => _texto = v),
            ),
          ),
        ]),
      ),
      Expanded(
        child: Dados<List<Map<String, Object?>>>(
          chave: (loja.versao, _periodo.inicio, _periodo.fim, _texto),
          carregar: () => loja.vendas.listar(_periodo, texto: _texto),
          construir: (context, l) {
            final ok = l.where((v) => v['status'] == 'concluida');
            final total = ok.fold<int>(0, (s, v) => s + (v['valor_total'] as int));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text('${ok.length} vendas · ${Fmt.moeda(total)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (l.isEmpty) const Vazio('Nenhuma venda no período.', icone: Icons.receipt_long),
              for (final v in l)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text('#${v['id_venda']} · ${v['produtos'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      Fmt.dataHora(DateTime.parse(v['data_hora'] as String)),
                      rotulo(formasPagamentoVenda, v['forma_pagamento'] as String),
                      if (v['nome_cliente'] != null) '${v['nome_cliente']}',
                      if (v['usuario'] != null && v['origem'] != 'importacao') 'vendedor: ${v['usuario']}',
                      if (v['origem'] == 'importacao') 'planilha',
                    ].join(' · ')),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(Fmt.moeda(v['valor_total'] as int),
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              decoration: v['status'] == 'cancelada' ? TextDecoration.lineThrough : null)),
                      v['status'] == 'cancelada'
                          ? const Selo('Cancelada', tipo: 'perigo')
                          : Selo(rotulo(statusPagamento, v['status_pagamento'] as String),
                              tipo: Selo.tipoDaSituacao(rotulo(statusPagamento, v['status_pagamento'] as String))),
                    ]),
                    onTap: () => _detalhe(context, v),
                  ),
                ),
            ]);
          },
        ),
      ),
    ]);
  }

  Future<void> _detalhe(BuildContext context, Map<String, Object?> v) => abrirFormulario(
        context,
        titulo: 'Venda #${v['id_venda']}',
        corpo: (c) {
          final loja = c.watch<Loja>();
          return Dados<List<Map<String, Object?>>>(
            chave: loja.versao,
            carregar: () => loja.vendas.itens(v['id_venda'] as int),
            construir: (c, itens) => ListView(padding: const EdgeInsets.all(16), children: [
              LinhaValor('Data', Fmt.dataHora(DateTime.parse(v['data_hora'] as String))),
              LinhaValor('Pagamento', rotulo(formasPagamentoVenda, v['forma_pagamento'] as String)),
              LinhaValor('Status', rotulo(statusPagamento, v['status_pagamento'] as String)),
              if (v['nome_cliente'] != null) LinhaValor('Cliente', '${v['nome_cliente']}'),
              if (v['usuario'] != null) LinhaValor('Vendedor', '${v['usuario']}'),
              const Divider(),
              for (final i in itens)
                LinhaValor('${Fmt.qtd(i['quantidade'] as num)} × ${i['descricao']}', Fmt.moeda(i['subtotal'] as num)),
              const Divider(),
              if ((v['desconto'] as int? ?? 0) > 0) LinhaValor('Desconto', '− ${Fmt.moeda(v['desconto'] as int)}'),
              LinhaValor('Total', Fmt.moeda(v['valor_total'] as int), destaque: true),
              if (v['observacao'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Obs.: ${v['observacao']}')),
              const SizedBox(height: 16),
              if (loja.sessao.master && v['status'] == 'concluida')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Cores.perigo, side: const BorderSide(color: Cores.perigo)),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancelar venda'),
                  onPressed: () async {
                    final motivo = await pedirTexto(c, 'Cancelar venda #${v['id_venda']}', rotulo: 'Motivo do cancelamento');
                    if (motivo == null || !c.mounted) return;
                    final ok = await executar(c, () => loja.vendas.cancelar(v['id_venda'] as int, motivo),
                        sucesso: 'Venda cancelada: estoque devolvido e caixa estornado.');
                    if (ok && c.mounted) Navigator.pop(c);
                  },
                ),
            ]),
          );
        },
      );
}

// ================================================================ RETIRADA
class _Retirada extends StatefulWidget {
  const _Retirada();
  @override
  State<_Retirada> createState() => _RetiradaState();
}

class _RetiradaState extends State<_Retirada> {
  final List<(Produto, TextEditingController)> _itens = [];
  final _desc = TextEditingController(text: 'Consumo próprio');

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Rolavel(children: [
      Secao(
        titulo: 'Retirada de mercadoria (pró-labore)',
        ajuda: 'Produtos levados para casa: baixam o estoque e entram como saída Pró-labore com forma Caixa/Estoque '
            '(não tiram dinheiro da gaveta). Para pró-labore em dinheiro, use Livro caixa › Nova saída › Pró-labore.',
        acao: TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Adicionar produto'),
          onPressed: () async {
            final p = await escolherProduto(context);
            if (p != null) setState(() => _itens.add((p, TextEditingController(text: '1'))));
          },
        ),
        child: Column(children: [
          if (_itens.isEmpty) const Vazio('Adicione os produtos retirados.', icone: Icons.shopping_basket_outlined),
          for (final (p, q) in _itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Text('${p.nome} (${Fmt.qtd(p.quantidade)} em estoque)')),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: q,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Qtd.', suffixText: p.granel ? 'kg' : 'un'),
                  ),
                ),
                IconButton(tooltip: 'Remover', onPressed: () => setState(() => _itens.removeWhere((e) => e.$1 == p)), icon: const Icon(Icons.delete_outline)),
              ]),
            ),
          TextField(controller: _desc, maxLength: 120, decoration: const InputDecoration(labelText: 'Descrição')),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _itens.isEmpty
                  ? null
                  : () async {
                      final ok = await executar(
                        context,
                        () => loja.caixa.retirarMercadoria(
                          itens: [for (final (p, q) in _itens) (idProduto: p.id!, quantidade: Fmt.numeroDeTexto(q.text) ?? 0)],
                          descricao: _desc.text,
                        ),
                        sucesso: 'Retirada registrada.',
                      );
                      if (ok) setState(_itens.clear);
                    },
              icon: const Icon(Icons.check),
              label: const Text('Registrar retirada'),
            ),
          ),
        ]),
      ),
    ]);
  }
}
