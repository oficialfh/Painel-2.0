import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/produto.dart';
import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/venda_viewmodel.dart';
import 'resultado_view.dart';
import 'tema.dart';
import 'widgets.dart';

/// Tela 2 — Nova venda (funcionalidade central).
class NovaVendaView extends StatefulWidget {
  const NovaVendaView({super.key});

  @override
  State<NovaVendaView> createState() => _NovaVendaViewState();
}

class _NovaVendaViewState extends State<NovaVendaView> {
  final _busca = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vm = context.read<VendaViewModel>();
      vm.limpar();
      vm.buscar('');
    });
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<bool> _confirmarSaida(VendaViewModel vm) async {
    if (vm.quantidades.isEmpty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Descartar esta venda?'),
        content: const Text('Os itens adicionados serão perdidos.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false), child: const Text('Continuar venda')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Descartar')),
        ],
      ),
    );
    return r ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VendaViewModel>();
    // Itens do carrinho primeiro, depois os demais resultados da busca.
    final idsCarrinho = vm.itensCarrinho.map((p) => p.id).toSet();
    final lista = <Produto>[
      ...vm.itensCarrinho,
      ...vm.resultadosBusca.where((p) => !idsCarrinho.contains(p.id)),
    ];

    return PopScope(
      canPop: vm.quantidades.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmarSaida(vm)) {
          vm.limpar();
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: Cabecalho(
          titulo: 'Nova venda',
          subtitulo: 'Itens do cliente',
          acaoEsquerda: BotaoCabecalho(
            icone: Icons.chevron_left,
            rotulo: 'Voltar',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            TextField(
              key: const Key('campoBusca'),
              controller: _busca,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Buscar produto',
                hintText: 'Digite o nome (ex.: ração)',
                prefixIcon: Icon(Icons.search),
                counterText: '',
              ),
              onChanged: vm.buscar,
            ),
            const SizedBox(height: 10),
            if (lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Nenhum produto encontrado. Cadastre produtos em Estoque.',
                    style: TextStyle(color: Cores.textoSec)),
              ),
            for (final p in lista) _ItemProduto(produto: p),
            const SizedBox(height: 8),
            const Text('Forma de pagamento',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 8),
            Row(children: [
              for (final f in formasPagamento) ...[
                Expanded(child: _BotaoPagamento(forma: f)),
                if (f != formasPagamento.last) const SizedBox(width: 6),
              ]
            ]),
            if (vm.erroGeral != null) ...[
              const SizedBox(height: 10),
              MensagemErro(vm.erroGeral!),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            decoration: const BoxDecoration(
                color: Cores.fundo, border: Border(top: BorderSide(color: Cores.borda))),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total (calculado)',
                    style: TextStyle(fontSize: 16, color: Cores.textoSec)),
                Text(Fmt.moeda(vm.total),
                    key: const Key('totalVenda'),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('botaoFinalizar'),
                onPressed: vm.podeFinalizar
                    ? () async {
                        final nav = Navigator.of(context);
                        final venda = await vm.finalizar();
                        if (venda != null) {
                          nav.pushReplacement(MaterialPageRoute(
                              builder: (_) => ResultadoView(venda: venda)));
                        }
                      }
                    : null,
                child: Text(vm.temErroEstoque
                    ? 'Corrija a quantidade para finalizar'
                    : (vm.salvando ? 'Salvando...' : 'Finalizar venda')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ItemProduto extends StatelessWidget {
  final Produto produto;
  const _ItemProduto({required this.produto});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VendaViewModel>();
    final q = vm.quantidadeDe(produto.id!);
    final erro = vm.erroDoItem(produto.id!);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: erro != null ? Cores.perigo : Cores.borda, width: erro != null ? 2 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(produto.nome,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        Text('${Fmt.moeda(produto.precoVenda)} · Disponível: ${produto.quantidade} ${produto.unidade}.',
            style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
        const SizedBox(height: 6),
        Row(children: [
          _BotaoQtd(
              key: Key('menos_${produto.id}'),
              simbolo: '−',
              rotulo: 'Diminuir ${produto.nome}',
              onTap: q > 0 ? () => vm.diminuir(produto) : null),
          SizedBox(
            width: 44,
            child: Text('$q',
                textAlign: TextAlign.center,
                semanticsLabel: 'Quantidade $q',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: erro != null ? Cores.perigo : Cores.texto)),
          ),
          _BotaoQtd(
              key: Key('mais_${produto.id}'),
              simbolo: '+',
              rotulo: 'Aumentar ${produto.nome}',
              onTap: q <= produto.quantidade ? () => vm.aumentar(produto) : null),
          const Spacer(),
          Text(Fmt.moeda(produto.precoVenda * q),
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: erro != null ? Cores.perigo : Cores.texto)),
        ]),
        if (erro != null) ...[const SizedBox(height: 8), MensagemErro(erro)],
      ]),
    );
  }
}

class _BotaoQtd extends StatelessWidget {
  final String simbolo, rotulo;
  final VoidCallback? onTap;
  const _BotaoQtd({super.key, required this.simbolo, required this.rotulo, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: rotulo,
      enabled: onTap != null,
      child: SizedBox(
        width: 48,
        height: 48,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
          child: Text(simbolo, style: const TextStyle(fontSize: 24)),
        ),
      ),
    );
  }
}

class _BotaoPagamento extends StatelessWidget {
  final String forma;
  const _BotaoPagamento({required this.forma});

  static const _icones = {
    'dinheiro': Icons.payments_outlined,
    'pix': Icons.qr_code_2,
    'debito': Icons.credit_card,
    'credito': Icons.credit_score,
  };

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VendaViewModel>();
    final sel = vm.formaPagamento == forma;
    final nome = nomesPagamento[forma]!;
    return Semantics(
      button: true,
      selected: sel,
      label: 'Pagamento $nome',
      child: Material(
        color: sel ? Cores.okFundo : Colors.white,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: sel ? Cores.verde : Cores.borda, width: sel ? 3 : 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: InkWell(
          key: Key('pag_$forma'),
          onTap: () => vm.escolherPagamento(forma),
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 60,
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_icones[forma], color: sel ? Cores.verde : Cores.texto),
                  Text(nome,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: sel ? Cores.verde : Cores.texto)),
                ]),
              ),
              if (sel)
                const Positioned(
                    top: 2, right: 5, child: Text('✔', style: TextStyle(color: Cores.verde))),
            ]),
          ),
        ),
      ),
    );
  }
}
