import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/produto.dart';
import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/caixa_viewmodel.dart';
import '../viewmodels/estoque_viewmodel.dart';
import 'estoque_view.dart';
import 'nova_venda_view.dart';
import 'tema.dart';
import 'widgets.dart';

/// Tela 3 — Resultado da venda e alertas de estoque/validade (RF06).
class ResultadoView extends StatefulWidget {
  final Venda? venda;
  const ResultadoView({super.key, this.venda});

  @override
  State<ResultadoView> createState() => _ResultadoViewState();
}

class _ResultadoViewState extends State<ResultadoView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<CaixaViewModel>().carregar();
      if (!mounted) return;
      await context.read<EstoqueViewModel>().atualizarAlertas();
    });
  }

  @override
  Widget build(BuildContext context) {
    final caixa = context.watch<CaixaViewModel>();
    final estoque = context.watch<EstoqueViewModel>();
    final venda = widget.venda;
    final hoje = DateTime.now();

    return Scaffold(
      appBar: Cabecalho(
        titulo: venda != null ? 'Venda concluída' : 'Alertas',
        subtitulo: 'Resultado e alertas',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.home_outlined,
          rotulo: 'Início',
          onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (venda != null)
            Semantics(
              liveRegion: true,
              child: Container(
                key: const Key('confirmacaoVenda'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Cores.okFundo,
                  border: Border.all(color: Cores.okBorda, width: 2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  const Icon(Icons.check_circle_outline, color: Cores.verde, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Venda registrada — ${Fmt.moeda(venda.valorTotal)}',
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF124726))),
                      Text(
                          '${nomesPagamento[venda.formaPagamento]} · ${venda.itens.length} itens · estoque atualizado'
                          '${venda.nomeCliente != null ? '\nCliente: ${venda.nomeCliente}' : ''}',
                          style: const TextStyle(color: Color(0xFF124726))),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Cores.borda),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Saldo de hoje', style: TextStyle(color: Cores.textoSec)),
              Text(Fmt.moeda(caixa.resumo.saldo),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(height: 14),
          _Secao(
            icone: Icons.warning_amber_rounded,
            cor: Cores.alerta,
            titulo: 'Estoque baixo (${estoque.alertasEstoque.length})',
          ),
          if (estoque.alertasEstoque.isEmpty)
            const _Vazio('Nenhum produto abaixo do mínimo.'),
          for (final p in estoque.alertasEstoque)
            _ItemAlerta(
              produto: p,
              detalhe:
                  'Atual: ${p.quantidade} ${p.unidade}. · Mínimo: ${p.estoqueMinimo} ${p.unidade}.',
              tipo: TipoAlerta.estoque,
              novo: estoque.novosAlertas.contains(p.id),
            ),
          const SizedBox(height: 10),
          _Secao(
            icone: Icons.schedule,
            cor: Cores.perigo,
            titulo: 'Vence em breve (${estoque.alertasValidade.length})',
          ),
          if (estoque.alertasValidade.isEmpty)
            const _Vazio('Nenhum produto vencendo nos próximos 30 dias.'),
          for (final p in estoque.alertasValidade)
            _ItemAlerta(
              produto: p,
              detalhe: _textoValidade(p, hoje),
              tipo: (p.diasParaVencer(hoje) ?? 0) < 0
                  ? TipoAlerta.vencido
                  : TipoAlerta.validade,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const EstoqueView())),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Ver estoque'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                key: const Key('botaoNovaVendaResultado'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
                onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const NovaVendaView())),
                icon: const Icon(Icons.add),
                label: const Text('Nova venda'),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  static String _textoValidade(Produto p, DateTime hoje) {
    final d = p.diasParaVencer(hoje)!;
    final data = Fmt.data(p.dataValidade!);
    String dias(int n) => n == 1 ? '1 dia' : '$n dias';
    if (d < 0) return 'Validade: $data (vencido há ${dias(-d)})';
    if (d == 0) return 'Validade: $data (vence hoje)';
    return 'Validade: $data (${dias(d)})';
  }
}

class _Secao extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String titulo;
  const _Secao({required this.icone, required this.cor, required this.titulo});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Row(children: [
          Icon(icone, color: cor, size: 22),
          const SizedBox(width: 8),
          Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  final String texto;
  const _Vazio(this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(texto, style: const TextStyle(color: Cores.textoSec)),
      );
}

class _ItemAlerta extends StatelessWidget {
  final Produto produto;
  final String detalhe;
  final TipoAlerta tipo;
  final bool novo;
  const _ItemAlerta(
      {required this.produto, required this.detalhe, required this.tipo, this.novo = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Cores.borda),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
              Text(produto.nome,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              if (novo)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    border: Border.all(color: Cores.alerta),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('NOVO',
                      style: TextStyle(
                          color: Cores.alerta, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
            ]),
            Text(detalhe, style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
          ]),
        ),
        SeloStatus(tipo),
      ]),
    );
  }
}
