import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/relatorios.dart';
import '../../data/repositorios.dart';
import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../graficos.dart';
import '../pdf_acao.dart';
import '../tema.dart';
import '../widgets.dart';
import 'caixa_page.dart' show LivroCaixa;

/// Financeiro: fluxo de caixa (realizado e projetado), lançamentos,
/// DRE simplificada e saídas por destino.
class FinanceiroPage extends StatefulWidget {
  const FinanceiroPage({super.key});

  @override
  State<FinanceiroPage> createState() => _FinanceiroPageState();
}

class _FinanceiroPageState extends State<FinanceiroPage> {
  late Periodo _periodo;

  @override
  void initState() {
    super.initState();
    final h = context.read<Loja>().agora();
    _periodo = Periodo.mes(h.year, h.month);
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Abas(
      cabecalho: CabecalhoPagina('Financeiro', subtitulo: 'Fluxo de caixa, DRE e despesas · ${_periodo.rotulo}', acoes: [
        SeletorPeriodo(
            periodo: _periodo, hoje: loja.agora(), historico: loja.relatorios.historicoCompleto, aoMudar: (p) => setState(() => _periodo = p)),
        BotaoPdf(periodo: _periodo, titulo: 'Relatório financeiro'),
      ]),
      abas: [
        ('Fluxo de caixa', Icons.waterfall_chart, _Fluxo(periodo: _periodo)),
        ('DRE', Icons.table_chart_outlined, _Dre(periodo: _periodo)),
        ('Despesas por destino', Icons.donut_large, _Destinos(periodo: _periodo)),
        ('Lançamentos', Icons.menu_book_outlined, const LivroCaixa(modulo: 'financeiro')),
      ],
    );
  }
}

class _Fluxo extends StatelessWidget {
  final Periodo periodo;
  const _Fluxo({required this.periodo});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<(Indicadores, List<Map<String, Object?>>, List<Conta>, List<Conta>)>(
      chave: (loja.versao, periodo.inicio, periodo.fim),
      carregar: () async {
        final hoje = loja.agora();
        final prox = Periodo.intervalo(hoje, hoje.add(const Duration(days: 30)));
        return (
          await loja.relatorios.indicadores(periodo),
          await loja.caixa.livro(periodo),
          [...await loja.contas.listar(tipo: 'receber', situacao: 'vencidas'), ...await loja.contas.listar(tipo: 'receber', periodo: prox)],
          [...await loja.contas.listar(tipo: 'pagar', situacao: 'vencidas'), ...await loja.contas.listar(tipo: 'pagar', periodo: prox)],
        );
      },
      construir: (context, d) {
        final (ind, livro, receber, pagar) = d;
        final porMes = periodo.dias > 62;
        final ent = <String, int>{}, sai = <String, int>{};
        String chave(DateTime t) => porMes ? '${t.year}-${t.month.toString().padLeft(2, '0')}' : Fmt.iso(t);
        final rotulos = <String>[];
        if (porMes) {
          for (var m = DateTime(periodo.inicio.year, periodo.inicio.month); m.isBefore(periodo.fim); m = DateTime(m.year, m.month + 1)) {
            rotulos.add(chave(m));
          }
        } else {
          for (var t = periodo.inicio; t.isBefore(periodo.fim); t = DateTime(t.year, t.month, t.day + 1)) {
            rotulos.add(chave(t));
          }
        }
        for (final m in livro) {
          final k = chave(DateTime.parse(m['data_hora'] as String));
          final v = m['valor'] as int;
          if (m['tipo'] == 'entrada') {
            if (m['destino'] != 'suprimento') ent[k] = (ent[k] ?? 0) + v;
          } else if (m['forma_pagamento'] != 'caixa_estoque' && m['destino'] != 'sangria') {
            sai[k] = (sai[k] ?? 0) + v;
          }
        }
        String curto(String k) => porMes ? Fmt.mesAnoCurto(DateTime.parse('$k-01')) : k.substring(8, 10);
        var acumulado = 0;
        final saldo = <Ponto>[];
        for (final k in rotulos) {
          acumulado += (ent[k] ?? 0) - (sai[k] ?? 0);
          saldo.add(Ponto(curto(k), acumulado));
        }
        final totR = receber.fold<int>(0, (s, c) => s + c.saldo), totP = pagar.fold<int>(0, (s, c) => s + c.saldo);
        final entradas = ind.entradas, saidas = ind.saidas - ind.retiradas;
        return Rolavel(children: [
          Grade(larguraMinima: 190, children: [
            Kpi(rotulo: 'Entradas', valor: Fmt.moeda(entradas), icone: Icons.call_received),
            Kpi(rotulo: 'Saídas (dinheiro/banco)', valor: Fmt.moeda(saidas), icone: Icons.call_made, cor: Cores.perigo),
            Kpi(rotulo: 'Saldo do período', valor: Fmt.moeda(entradas - saidas), icone: Icons.account_balance_wallet_outlined,
                cor: entradas - saidas >= 0 ? Cores.azul : Cores.perigo),
            Kpi(rotulo: 'Retiradas em mercadoria', valor: Fmt.moeda(ind.retiradas), icone: Icons.shopping_basket_outlined, cor: Cores.serie[5],
                detalhe: 'Não saem da gaveta'),
          ]),
          Secao(
            titulo: 'Entradas × saídas ${porMes ? 'por mês' : 'por dia'}',
            child: GraficoColunas(
              pontos: [for (final k in rotulos) Ponto(curto(k), ent[k] ?? 0)],
              segunda: [for (final k in rotulos) Ponto(curto(k), sai[k] ?? 0)],
              nomePrimeira: 'Entradas',
              nomeSegunda: 'Saídas',
            ),
          ),
          Secao(titulo: 'Saldo acumulado no período', child: GraficoLinha(pontos: saldo)),
          Secao(
            titulo: 'Fluxo projetado (vencidas + próximos 30 dias)',
            ajuda: 'O que deve entrar e sair com base nas contas em aberto.',
            child: Column(children: [
              LinhaValor('A receber', Fmt.moeda(totR), cor: Cores.azul),
              LinhaValor('A pagar', '− ${Fmt.moeda(totP)}', cor: Cores.perigo),
              const Divider(),
              LinhaValor('Saldo projetado', Fmt.moeda(totR - totP), destaque: true, cor: totR - totP >= 0 ? Cores.verde : Cores.perigo),
            ]),
          ),
        ]);
      },
    );
  }
}

class _Dre extends StatefulWidget {
  final Periodo periodo;
  const _Dre({required this.periodo});
  @override
  State<_Dre> createState() => _DreState();
}

class _DreState extends State<_Dre> {
  bool _porCompras = true;

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final p = widget.periodo;
    return Dados<(Indicadores, List<Serie>, List<Serie>, EmpresaConfig)>(
      chave: (loja.versao, p.inicio, p.fim),
      carregar: () async => (
        await loja.relatorios.indicadores(p),
        await loja.relatorios.porFormaPagamento(p),
        await loja.relatorios.saidasPorDestino(p),
        await loja.config.carregar(),
      ),
      construir: (context, d) {
        final (ind, formas, destinos, cfg) = d;
        int dest(String k) => destinos.where((s) => s.rotulo == k).fold(0, (s, e) => s + e.valor);
        int forma(String k) => formas.where((s) => s.rotulo == k).fold(0, (s, e) => s + e.valor);
        final bruta = ind.faturamento + ind.descontos;
        final taxas = (forma('debito') * cfg.taxaDebito / 100 + forma('credito') * cfg.taxaCredito / 100 +
                forma('credito_parcelado') * cfg.taxaParcelado / 100)
            .round();
        final liquida = ind.faturamento - taxas;
        final custo = _porCompras ? ind.compras : ind.faturamento - ind.lucroBruto;
        final lucroBruto = liquida - custo;
        final despesas = [
          ('desp_loja', dest('desp_loja')),
          ('dp_rh', dest('dp_rh')),
          ('mei_impostos', dest('mei_impostos')),
          ('manutencao', dest('manutencao')),
        ];
        final totDesp = despesas.fold<int>(0, (s, e) => s + e.$2);
        final operacional = lucroBruto - totDesp;
        final proLabore = dest('pro_labore');
        final invest = dest('investimentos');
        final finalR = operacional - proLabore - invest;
        String pct(int v) => ind.faturamento == 0 ? '' : Fmt.percentual(v / ind.faturamento);
        Widget linha(String r, int v, {bool destaque = false, bool negativo = false, int nivel = 0}) => Padding(
              padding: EdgeInsets.only(left: 12.0 * nivel, top: destaque ? 6 : 2, bottom: destaque ? 6 : 2),
              child: Row(children: [
                Expanded(child: Text(r, style: TextStyle(fontWeight: destaque ? FontWeight.w800 : FontWeight.w500))),
                SizedBox(width: 70, child: Text(pct(v), textAlign: TextAlign.right, style: const TextStyle(color: Cores.textoSec, fontSize: 12))),
                SizedBox(
                  width: 130,
                  child: Text('${negativo ? '− ' : ''}${Fmt.moeda(v)}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontWeight: destaque ? FontWeight.w800 : FontWeight.w500,
                          color: destaque ? (v >= 0 ? Cores.verde : Cores.perigo) : (negativo ? Cores.perigoTexto : null))),
                ),
              ]),
            );
        return Rolavel(children: [
          Secao(
            titulo: 'DRE simplificada · ${p.rotulo}',
            ajuda: 'Demonstrativo de resultado gerencial (não substitui o contador).',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Custo = compras do período'), tooltip: 'Regime de caixa, como na planilha'),
                  ButtonSegment(value: false, label: Text('Custo = custo dos produtos vendidos')),
                ],
                selected: {_porCompras},
                onSelectionChanged: (s) => setState(() => _porCompras = s.first),
              ),
              const SizedBox(height: 12),
              linha('Receita bruta de vendas', bruta),
              linha('(−) Descontos concedidos', ind.descontos, negativo: true, nivel: 1),
              linha('(−) Taxas de cartão (estimadas)', taxas, negativo: true, nivel: 1),
              linha('= Receita líquida', liquida, destaque: true),
              linha(_porCompras ? '(−) Compras de mercadoria (fornecedores)' : '(−) Custo dos produtos vendidos (CMV)', custo, negativo: true, nivel: 1),
              linha('= Lucro bruto', lucroBruto, destaque: true),
              for (final (k, v) in despesas) linha('(−) ${rotulo(destinosSaida, k)}', v, negativo: true, nivel: 1),
              linha('= Resultado operacional', operacional, destaque: true),
              linha('(−) Pró-labore (dinheiro e mercadoria)', proLabore, negativo: true, nivel: 1),
              linha('(−) Investimentos', invest, negativo: true, nivel: 1),
              const Divider(),
              linha('= Resultado final do período', finalR, destaque: true),
              if (cfg.taxaDebito == 0 && cfg.taxaCredito == 0)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Taxas de cartão zeradas: informe as taxas em Configurações para estimar o valor líquido.',
                      style: TextStyle(color: Cores.alerta, fontSize: 12.5)),
                ),
              if (!_porCompras)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('O CMV usa o custo cadastrado de cada produto. Vendas importadas sem custo ficam com custo zero.',
                      style: TextStyle(color: Cores.textoSec, fontSize: 12.5)),
                ),
            ]),
          ),
        ]);
      },
    );
  }
}

class _Destinos extends StatelessWidget {
  final Periodo periodo;
  const _Destinos({required this.periodo});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<(List<Serie>, List<Serie>, List<Serie>)>(
      chave: (loja.versao, periodo.inicio, periodo.fim),
      carregar: () async => (
        await loja.relatorios.saidasPorDestino(periodo),
        await loja.relatorios.fornecedoresPagos(periodo),
        await loja.relatorios.porFormaPagamento(periodo),
      ),
      construir: (context, d) {
        final (destinos, fornecedores, formas) = d;
        final nomes = {...destinosSaida, ...destinosInternos};
        final total = destinos.fold<int>(0, (s, e) => s + e.valor);
        return Rolavel(children: [
          Secao(titulo: 'Saídas por destino', child: GraficoRosca(pontos: [for (final s in destinos) Ponto(rotulo(nomes, s.rotulo), s.valor)])),
          Secao(
            titulo: 'Detalhe',
            child: Tabela(
              colunas: const ['Destino', 'Lançamentos', 'Valor', '%'],
              numericas: const {1, 2, 3},
              linhas: [
                for (final s in destinos)
                  [
                    Text(rotulo(nomes, s.rotulo)),
                    Text('${s.quantidade}'),
                    Text(Fmt.moeda(s.valor)),
                    Text(total == 0 ? '—' : Fmt.percentual(s.valor / total)),
                  ],
              ],
            ),
          ),
          Secao(titulo: 'Fornecedores mais pagos', child: BarrasHorizontais(pontos: [for (final s in fornecedores) Ponto(s.rotulo, s.valor)], cor: Cores.serie[3])),
          Secao(
            titulo: 'Entradas por forma de pagamento',
            child: GraficoRosca(pontos: [for (final s in formas) Ponto(rotulo(formasPagamentoVenda, s.rotulo), s.valor)]),
          ),
        ]);
      },
    );
  }
}
