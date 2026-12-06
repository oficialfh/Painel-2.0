import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/relatorios.dart';
import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../graficos.dart';
import '../pdf_acao.dart';
import '../tema.dart';
import '../widgets.dart';

class _Analise {
  final Indicadores ind;
  final List<Alerta> alertas;
  final List<Mensal> meses;
  final List<Serie> formas;
  final List<Serie> dias;
  final List<Serie> semana;
  final List<Serie> categorias;
  final List<Serie> faixas;
  final List<Serie> clientes;
  final List<Serie> fornecedores;
  final List<Serie> tipos;
  final List<Serie> especies;
  final List<Serie> horas;
  final Map<String, Map<String, int>> formasMes;
  const _Analise(this.ind, this.alertas, this.meses, this.formas, this.dias, this.semana, this.categorias, this.faixas,
      this.clientes, this.fornecedores, this.tipos, this.especies, this.horas, this.formasMes);
}

/// Análise da loja: o "Painel da Loja" completo dentro do app — 8
/// indicadores, 6 pontos de atenção automáticos, gráficos e rankings,
/// recalculados para qualquer período (padrão: todo o histórico).
class AnalisePage extends StatefulWidget {
  const AnalisePage({super.key});

  @override
  State<AnalisePage> createState() => _AnalisePageState();
}

class _AnalisePageState extends State<AnalisePage> {
  Periodo? _periodo;

  @override
  void initState() {
    super.initState();
    context.read<Loja>().relatorios.historicoCompleto().then((p) {
      if (mounted) setState(() => _periodo = p);
    });
  }

  Future<_Analise> _carregar(Loja loja, Periodo p) async {
    final r = loja.relatorios;
    return _Analise(
      await r.indicadores(p),
      await r.alertas(p),
      await r.mensal(p),
      await r.porFormaPagamento(p),
      p.dias <= 400 ? await r.porDia(p) : const [],
      await r.porDiaSemana(p),
      await r.porCategoria(p),
      await r.porFaixaValor(p),
      await r.topClientes(p, limite: 10),
      await r.fornecedoresPagos(p, limite: 12),
      await r.porFormaVenda(p),
      await r.porEspecie(p),
      await r.porHora(p),
      await r.formasPorMes(p),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final p = _periodo;
    if (p == null) return const Center(child: CircularProgressIndicator());
    return Column(children: [
      CabecalhoPagina('Análise da loja', subtitulo: 'Painel da Loja completo · ${p.rotulo}', acoes: [
        SeletorPeriodo(periodo: p, hoje: loja.agora(), historico: loja.relatorios.historicoCompleto, aoMudar: (n) => setState(() => _periodo = n)),
        BotaoPdf(periodo: p, titulo: 'Análise da loja'),
      ]),
      Expanded(
        child: Dados<_Analise>(
          chave: (loja.versao, p.inicio, p.fim),
          carregar: () => _carregar(loja, p),
          construir: (context, a) => _conteudo(a, p),
        ),
      ),
    ]);
  }

  Widget _par(Widget a, Widget b, {int flexA = 1, int flexB = 1}) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 900) return Column(children: [a, const SizedBox(height: 12), b]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: flexA, child: a),
          const SizedBox(width: 12),
          Expanded(flex: flexB, child: b),
        ]);
      });

  Widget _conteudo(_Analise a, Periodo p) {
    final i = a.ind;
    final cheios = a.meses.where((m) => m.receita > 0).toList();
    var acum = 0;
    final acumulado = [
      for (final m in a.meses)
        () {
          acum += m.resultado;
          return Ponto(Fmt.mesAnoCurto(m.mes), acum);
        }()
    ];
    final mm7 = <Ponto>[];
    for (var k = 0; k < a.dias.length; k++) {
      final janela = a.dias.sublist((k - 6).clamp(0, k), k + 1);
      mm7.add(Ponto(a.dias[k].rotulo.substring(8, 10), janela.fold<int>(0, (s, d) => s + d.valor) / janela.length));
    }
    final totFormas = a.formas.fold<int>(0, (s, e) => s + e.valor);
    final totFaixa = a.faixas.fold<int>(0, (s, e) => s + e.valor);
    final formasChaves = a.formas.map((f) => f.rotulo).toList();
    return Rolavel(children: [
      Grade(larguraMinima: 200, children: [
        Kpi(rotulo: 'Receita', valor: Fmt.moeda(i.faturamento), icone: Icons.payments_outlined, detalhe: '${i.diasComVenda} dias com venda'),
        Kpi(rotulo: 'Vendas', valor: '${i.vendas}', icone: Icons.shopping_bag_outlined, cor: Cores.azul,
            detalhe: i.diasComVenda == 0 ? null : '${(i.vendas / i.diasComVenda).toStringAsFixed(1).replaceAll('.', ',')} por dia com venda'),
        Kpi(rotulo: 'Ticket médio', valor: Fmt.moeda(i.ticketMedio), icone: Icons.receipt_outlined, cor: Cores.serie[2],
            detalhe: 'Maior venda: ${Fmt.moeda(i.maiorVenda)}'),
        Kpi(rotulo: 'Compras (fornecedores)', valor: Fmt.moeda(i.compras), icone: Icons.local_shipping_outlined, cor: Cores.serie[3],
            detalhe: i.faturamento == 0 ? null : '${Fmt.percentual(i.compras / i.faturamento)} da receita'),
        Kpi(rotulo: 'Salários (DP & RH)', valor: Fmt.moeda(i.pessoal), icone: Icons.badge_outlined, cor: Cores.serie[6]),
        Kpi(rotulo: 'Resultado', valor: Fmt.moeda(i.resultado), icone: Icons.trending_up, cor: i.resultado >= 0 ? Cores.verde : Cores.perigo,
            detalhe: 'Receita − compras − salários'),
        Kpi(rotulo: 'Clientes identificados', valor: '${i.clientesIdentificados}', icone: Icons.people_alt_outlined, cor: Cores.serie[4],
            detalhe: '${i.clientesRecorrentes} compraram 3+ vezes'),
        Kpi(rotulo: 'A receber (fiado)', valor: Fmt.moeda(i.aReceberAberto), icone: Icons.schedule, cor: Cores.alerta),
      ]),
      Grade(larguraMinima: 300, children: [
        for (final al in a.alertas)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Selo(al.titulo, tipo: al.tipo == 'ruim' ? 'perigo' : al.tipo == 'atencao' ? 'atencao' : 'ok'),
                const SizedBox(width: 10),
                Expanded(child: Text(al.texto, style: const TextStyle(fontSize: 13))),
              ]),
            ),
          ),
      ]),
      _par(
        Secao(
          titulo: 'Receita, compras e resultado por mês',
          ajuda: 'Resultado = receita − compras − salários.',
          child: Column(children: [
            GraficoColunas(
              pontos: [for (final m in a.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.receita)],
              segunda: [for (final m in a.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.compras + m.pessoal)],
              nomePrimeira: 'Receita',
              nomeSegunda: 'Compras + salários',
              altura: 260,
            ),
          ]),
        ),
        Secao(
          titulo: 'Formas de pagamento',
          ajuda: 'Participação na receita (pagamentos combinados separados)',
          child: GraficoRosca(pontos: [for (final s in a.formas) Ponto(rotulo(formasPagamentoVenda, s.rotulo), s.valor)]),
        ),
        flexA: 2,
      ),
      if (a.dias.isNotEmpty)
        Secao(
          titulo: 'Faturamento diário',
          ajuda: 'Valor vendido por dia e média móvel de 7 dias. Dias sem venda aparecem em zero.',
          child: GraficoLinha(
            pontos: [for (final d in a.dias) Ponto(d.rotulo.substring(8, 10), d.valor)],
            segunda: mm7,
            nomePrimeira: 'Por dia',
            nomeSegunda: 'Média 7 dias',
            altura: 240,
          ),
        ),
      _par(
        Secao(titulo: 'Resultado acumulado', ajuda: 'Soma mês a mês de receita − compras − salários', child: GraficoLinha(pontos: acumulado, cor: Cores.verde)),
        Secao(
          titulo: 'Compras sobre a receita',
          ajuda: 'Quanto da receita do mês foi reposto em mercadoria',
          child: GraficoColunas(
            moeda: false,
            cor: Cores.serie[3],
            pontos: [for (final m in a.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.receita == 0 ? 0 : (m.compras * 100 / m.receita).round())],
          ),
        ),
      ),
      _par(
        Secao(
          titulo: 'Número de vendas e ticket médio',
          ajuda: 'Azul: vendas no mês. Amarelo: valor médio por venda (R\$).',
          child: Column(children: [
            GraficoColunas(moeda: false, cor: Cores.azul, altura: 160, pontos: [for (final m in a.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.vendas)]),
            GraficoLinha(altura: 140, cor: Cores.serie[2], pontos: [for (final m in a.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.ticket)]),
          ]),
        ),
        Secao(
          titulo: 'Formas de pagamento por mês',
          ajuda: 'Participação de cada forma na receita do mês',
          child: Tabela(
            colunas: ['Mês', for (final f in formasChaves) rotulo(formasPagamentoVenda, f)],
            numericas: {for (var k = 1; k <= formasChaves.length; k++) k},
            linhas: [
              for (final e in a.formasMes.entries)
                () {
                  final tot = e.value.values.fold<int>(0, (s, v) => s + v);
                  return <Widget>[
                    Text(Fmt.mesAnoCurto(DateTime.parse('${e.key}-01'))),
                    for (final f in formasChaves) Text(tot == 0 ? '—' : Fmt.percentual((e.value[f] ?? 0) / tot, casas: 0)),
                  ];
                }(),
            ],
          ),
        ),
      ),
      _par(
        Secao(
          titulo: 'Receita média por dia da semana',
          ajuda: 'Total do dia dividido pelos dias do calendário no período',
          child: GraficoColunas(pontos: [for (final s in a.semana) Ponto(s.rotulo, s.valor)], cor: Cores.serie[4]),
        ),
        Secao(
          titulo: 'Receita por categoria de produto',
          child: BarrasHorizontais(pontos: [for (final s in a.categorias) Ponto(rotulo(categorias, s.rotulo), s.valor)]),
        ),
        flexB: 2,
      ),
      _par(
        Secao(
          titulo: 'Vendas por faixa de valor (R\$)',
          ajuda: 'Quantidade de vendas e fatia da receita em cada faixa',
          child: Column(children: [
            GraficoColunas(moeda: false, cor: Cores.serie[2], pontos: [for (final s in a.faixas) Ponto(s.rotulo, s.quantidade)]),
            for (final s in a.faixas)
              if (s.quantidade > 0)
                LinhaValor('R\$ ${s.rotulo}: ${s.quantidade} vendas', totFaixa == 0 ? '—' : '${Fmt.percentual(s.valor / totFaixa, casas: 0)} da receita'),
          ]),
        ),
        Secao(
          titulo: 'Maiores clientes identificados',
          ajuda: 'Receita acumulada e número de compras. Nomes genéricos (como "Vizinha") ficam de fora.',
          child: BarrasHorizontais(
            pontos: [for (final s in a.clientes) Ponto(s.rotulo, s.valor)],
            cor: Cores.azul,
            detalhe: (pt) {
              final s = a.clientes.firstWhere((c) => c.rotulo == pt.rotulo);
              return '${Fmt.moeda(s.valor)} · ${s.quantidade}x';
            },
          ),
        ),
      ),
      Secao(
        titulo: 'Para quem a loja paga',
        ajuda: 'Total pago por fornecedor e número de pagamentos. Salários ficam fora desta lista.',
        child: BarrasHorizontais(
          pontos: [for (final s in a.fornecedores) Ponto(s.rotulo, s.valor)],
          cor: Cores.serie[3],
          detalhe: (pt) {
            final s = a.fornecedores.firstWhere((c) => c.rotulo == pt.rotulo);
            return '${Fmt.moeda(s.valor)} · ${s.quantidade} pagamentos';
          },
        ),
      ),
      _par(
        Secao(
          titulo: 'Vendas por tipo (forma de venda)',
          child: GraficoRosca(pontos: [
            for (final s in a.tipos) Ponto(s.rotulo == 'nao_informado' ? 'Não informado' : rotulo(formasVenda, s.rotulo), s.valor)
          ]),
        ),
        Secao(
          titulo: 'Vendas por espécie',
          child: GraficoRosca(pontos: [
            for (final s in a.especies) Ponto(s.rotulo == 'nao_informado' ? 'Não informado' : rotulo(especies, s.rotulo), s.valor)
          ]),
        ),
      ),
      if (a.horas.isNotEmpty)
        Secao(
          titulo: 'Movimento por horário',
          ajuda: 'Só vendas com hora registrada',
          child: GraficoColunas(pontos: [for (final s in a.horas) Ponto(s.rotulo, s.valor)], cor: Cores.azul),
        ),
      Text(
        'Período: ${Fmt.data(p.inicio)} a ${Fmt.data(p.fim.subtract(const Duration(days: 1)))} · '
        '${cheios.length} meses com venda · formas de pagamento somam ${Fmt.moeda(totFormas)}. '
        'Categorias de produtos importados são estimadas pelo nome; revise em Cadastrar produtos › Incompletos. '
        'Compras são pagamentos a fornecedores, não custo contábil.',
        style: const TextStyle(fontSize: 12, color: Cores.textoSec),
      ),
    ]);
  }
}
