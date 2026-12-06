import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/produto.dart';
import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/cliente_viewmodel.dart';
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

  Future<void> _escolherCliente(VendaViewModel vm) async {
    final clientes = context.read<ClienteViewModel>();
    await clientes.carregar();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        builder: (c, scroll) => ChangeNotifierProvider.value(
          value: clientes,
          child: Consumer<ClienteViewModel>(
            builder: (c, cvm, _) => ListView(
              controller: scroll,
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Escolher cliente',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  maxLength: 80,
                  decoration: const InputDecoration(
                      labelText: 'Buscar cliente',
                      prefixIcon: Icon(Icons.search),
                      counterText: ''),
                  onChanged: (t) => cvm.carregar(filtro: t),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Venda sem cliente'),
                  onTap: () {
                    vm.escolherCliente(null);
                    Navigator.pop(c);
                  },
                ),
                for (final cli in cvm.clientes)
                  ListTile(
                    leading: const Icon(Icons.person, color: Cores.verde),
                    title: Text(cli.nome,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(cli.telefone ?? 'Sem telefone'),
                    onTap: () {
                      vm.escolherCliente(cli);
                      Navigator.pop(c);
                    },
                  ),
                if (cvm.clientes.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Nenhum cliente encontrado. Cadastre em Início › Clientes.',
                        style: TextStyle(color: Cores.textoSec)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VendaViewModel>();
    final idsCarrinho = vm.itensCarrinho.map((p) => p.id).toSet();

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
              onChanged: (t) {
                vm.buscar(t);
                setState(() {});
              },
            ),
            if (_busca.text.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              if (vm.resultadosBusca.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Nenhum produto encontrado com esse nome.',
                      style: TextStyle(color: Cores.textoSec)),
                ),
              for (final p in vm.resultadosBusca)
                _ResultadoBusca(
                  produto: p,
                  noCarrinho: idsCarrinho.contains(p.id),
                  onAdicionar: () {
                    vm.adicionarDaBusca(p);
                    _busca.clear();
                    FocusScope.of(context).unfocus();
                  },
                ),
            ],
            const SizedBox(height: 14),
            Semantics(
              header: true,
              child: Text('Itens da venda (${vm.itensCarrinho.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 8),
            if (vm.itensCarrinho.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: Cores.borda),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(children: [
                  Icon(Icons.shopping_basket_outlined, color: Cores.textoSec),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Busque um produto acima e toque em "Adicionar".',
                        style: TextStyle(color: Cores.textoSec, fontSize: 15)),
                  ),
                ]),
              ),
            for (final p in vm.itensCarrinho) _ItemProduto(produto: p),
            const SizedBox(height: 8),
            const Text('Cliente (opcional)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 8),
            _SeletorCliente(onEscolher: () => _escolherCliente(vm)),
            const SizedBox(height: 14),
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

class _SeletorCliente extends StatelessWidget {
  final VoidCallback onEscolher;
  const _SeletorCliente({required this.onEscolher});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VendaViewModel>();
    final c = vm.cliente;
    return Semantics(
      button: true,
      label: c == null ? 'Escolher cliente, opcional' : 'Cliente ${c.nome}. Trocar',
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: c == null ? Cores.borda : Cores.verde, width: 2),
            borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          key: const Key('seletorCliente'),
          onTap: onEscolher,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Icon(c == null ? Icons.person_add_alt : Icons.person,
                    color: Cores.verde),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(c?.nome ?? 'Toque para escolher (ou deixe sem cliente)',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: c == null ? FontWeight.w400 : FontWeight.w700,
                          color: c == null ? Cores.textoSec : Cores.texto)),
                ),
                if (c != null)
                  IconButton(
                    tooltip: 'Remover cliente',
                    onPressed: () => vm.escolherCliente(null),
                    icon: const Icon(Icons.close),
                  )
                else
                  const Icon(Icons.chevron_right),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resultado da busca: só serve para ADICIONAR o produto à venda.
class _ResultadoBusca extends StatelessWidget {
  final Produto produto;
  final bool noCarrinho;
  final VoidCallback onAdicionar;
  const _ResultadoBusca(
      {required this.produto, required this.noCarrinho, required this.onAdicionar});

  @override
  Widget build(BuildContext context) {
    final semEstoque = produto.quantidade <= 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Cores.borda),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(produto.nome,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(
                '${Fmt.moeda(produto.precoVenda)} · Disponível: ${produto.quantidade} ${produto.unidade}.'
                '${noCarrinho ? ' · Já na venda' : ''}',
                style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
          ]),
        ),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            key: Key('adicionar_${produto.id}'),
            style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            onPressed: semEstoque ? null : onAdicionar,
            icon: const Icon(Icons.add),
            label: Text(semEstoque ? 'Sem estoque' : 'Adicionar'),
          ),
        ),
      ]),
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
