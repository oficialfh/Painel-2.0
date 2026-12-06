import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/financeiro_repository.dart';
import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/financeiro_viewmodel.dart';
import 'tema.dart';
import 'widgets.dart';

/// Dashboard Financeiro: indicadores, vendas por dia, formas de pagamento e
/// produtos mais vendidos. Todos os gráficos trazem o valor em TEXTO (RNF04).
class FinanceiroView extends StatefulWidget {
  const FinanceiroView({super.key});

  @override
  State<FinanceiroView> createState() => _FinanceiroViewState();
}

class _FinanceiroViewState extends State<FinanceiroView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<FinanceiroViewModel>().carregar());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FinanceiroViewModel>();
    final ind = vm.indicadores;
    return Scaffold(
      appBar: Cabecalho(
        titulo: 'Financeiro',
        subtitulo: 'Dashboard · ${nomesPeriodo[vm.periodo]}',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: vm.carregar,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            SegmentedButton<Periodo>(
              segments: [
                for (final p in Periodo.values)
                  ButtonSegment(value: p, label: Text(nomesPeriodo[p]!)),
              ],
              selected: {vm.periodo},
              onSelectionChanged: (s) => vm.escolher(s.first),
              style: const ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size(48, 48))),
            ),
            const SizedBox(height: 12),
            if (ind == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Row(children: [
                _Kpi(
                    rotulo: 'Faturamento',
                    valor: Fmt.moeda(ind.faturamento),
                    icone: Icons.trending_up,
                    cor: Cores.verde),
                const SizedBox(width: 8),
                _Kpi(
                    rotulo: 'Lucro bruto',
                    valor: Fmt.moeda(ind.lucroBruto),
                    detalhe: 'Margem ${ind.margem.toStringAsFixed(1)}%',
                    icone: Icons.savings_outlined,
                    cor: Cores.verde),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _Kpi(
                    rotulo: 'Vendas',
                    valor: '${ind.quantidadeVendas}',
                    detalhe: 'Ticket médio ${Fmt.moeda(ind.ticketMedio)}',
                    icone: Icons.receipt_long,
                    cor: Cores.azul),
                const SizedBox(width: 8),
                _Kpi(
                    rotulo: 'Saídas de caixa',
                    valor: Fmt.moeda(ind.saidas),
                    icone: Icons.trending_down,
                    cor: Cores.perigo),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _Kpi(
                    rotulo: 'Resultado (vendas − saídas)',
                    valor: Fmt.moeda(ind.resultado),
                    icone: ind.resultado >= 0 ? Icons.check_circle_outline : Icons.error_outline,
                    cor: ind.resultado >= 0 ? Cores.verde : Cores.perigo),
                const SizedBox(width: 8),
                _Kpi(
                    rotulo: 'Valor em estoque (custo)',
                    valor: Fmt.moeda(ind.valorEmEstoque),
                    icone: Icons.inventory_2_outlined,
                    cor: Cores.alerta),
              ]),
              const SizedBox(height: 16),
              _Painel(
                titulo: 'Faturamento por dia',
                child: _GraficoDias(dias: vm.porDia),
              ),
              const SizedBox(height: 12),
              _Painel(
                titulo: 'Formas de pagamento',
                child: vm.porPagamento.isEmpty
                    ? const _SemDados()
                    : _Barras(
                        itens: [
                          for (final f in vm.porPagamento)
                            (nomesPagamento[f.chave] ?? f.chave, f.valor, '${f.quantidade} vendas'),
                        ],
                        total: ind.faturamento,
                      ),
              ),
              const SizedBox(height: 12),
              _Painel(
                titulo: 'Produtos mais vendidos',
                child: vm.maisVendidos.isEmpty
                    ? const _SemDados()
                    : Column(children: [
                        for (var i = 0; i < vm.maisVendidos.length; i++)
                          _LinhaRanking(posicao: i + 1, item: vm.maisVendidos[i]),
                      ]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String rotulo, valor;
  final String? detalhe;
  final IconData icone;
  final Color cor;
  const _Kpi(
      {required this.rotulo,
      required this.valor,
      this.detalhe,
      required this.icone,
      required this.cor});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          label: '$rotulo: $valor${detalhe != null ? ', $detalhe' : ''}',
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Cores.borda),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icone, color: cor, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(rotulo,
                      style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
                ),
              ]),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(valor,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              if (detalhe != null)
                Text(detalhe!, style: const TextStyle(color: Cores.textoSec, fontSize: 12)),
            ]),
          ),
        ),
      );
}

class _Painel extends StatelessWidget {
  final String titulo;
  final Widget child;
  const _Painel({required this.titulo, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Cores.borda),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            header: true,
            child: Text(titulo,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

class _SemDados extends StatelessWidget {
  const _SemDados();
  @override
  Widget build(BuildContext context) => const Text('Sem vendas no período.',
      style: TextStyle(color: Cores.textoSec));
}

/// Gráfico de colunas simples (sem biblioteca externa), com rótulos em texto.
class _GraficoDias extends StatelessWidget {
  final List<ValorPorChave> dias;
  const _GraficoDias({required this.dias});

  @override
  Widget build(BuildContext context) {
    if (dias.every((d) => d.valor == 0)) return const _SemDados();
    final maximo = dias.map((d) => d.valor).reduce((a, b) => a > b ? a : b);
    final mostrarTodos = dias.length <= 7;
    return SizedBox(
      height: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < dias.length; i++)
            Expanded(
              child: Semantics(
                label:
                    '${_rotulo(dias[i].chave)}: ${Fmt.moeda(dias[i].valor)}, ${dias[i].quantidade} vendas',
                excludeSemantics: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: mostrarTodos ? 4 : 1),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (mostrarTodos && dias[i].valor > 0)
                        FittedBox(
                          child: Text(_curto(dias[i].valor),
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      const SizedBox(height: 2),
                      Container(
                        height: maximo == 0 ? 0 : 110 * dias[i].valor / maximo,
                        decoration: BoxDecoration(
                          color: Cores.verde,
                          borderRadius:
                              const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (mostrarTodos || i % 5 == 0 || i == dias.length - 1)
                        FittedBox(
                          child: Text(_rotulo(dias[i].chave),
                              style: const TextStyle(
                                  fontSize: 11, color: Cores.textoSec)),
                        )
                      else
                        const Text(' ', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _rotulo(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}';
  static String _curto(int centavos) {
    final reais = centavos / 100;
    return reais >= 1000 ? 'R\$ ${(reais / 1000).toStringAsFixed(1)}k' : 'R\$ ${reais.round()}';
  }
}

/// Barras horizontais com valor e percentual por extenso.
class _Barras extends StatelessWidget {
  final List<(String, int, String)> itens;
  final int total;
  const _Barras({required this.itens, required this.total});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final (nome, valor, detalhe) in itens)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(nome, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Text(
                  '${Fmt.moeda(valor)} · ${total == 0 ? 0 : (valor * 100 / total).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : valor / total,
                minHeight: 12,
                backgroundColor: Cores.fundo,
                color: Cores.azul,
              ),
            ),
            Text(detalhe, style: const TextStyle(color: Cores.textoSec, fontSize: 12)),
          ]),
        ),
    ]);
  }
}

class _LinhaRanking extends StatelessWidget {
  final int posicao;
  final ValorPorChave item;
  const _LinhaRanking({required this.posicao, required this.item});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: posicao == 1 ? Cores.amarelo : Cores.okFundo,
            child: Text('$posicao',
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: Cores.texto, fontSize: 14)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(item.chave, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${item.quantidade} un.',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(Fmt.moeda(item.valor),
                style: const TextStyle(color: Cores.textoSec, fontSize: 12)),
          ]),
        ]),
      );
}
