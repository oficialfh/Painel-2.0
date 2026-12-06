import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../utils/formatters.dart';
import 'tema.dart';
import 'widgets.dart';

/// Ponto de um gráfico: rótulo curto e valor (centavos ou quantidade).
class Ponto {
  final String rotulo;
  final num valor;
  const Ponto(this.rotulo, this.valor);
}

String _eixo(num v, bool moeda) => moeda ? Fmt.moedaCurta(v) : Fmt.qtd(v);

/// Gráfico de colunas verticais (uma ou duas séries).
class GraficoColunas extends StatelessWidget {
  final List<Ponto> pontos;
  final List<Ponto>? segunda;
  final String? nomePrimeira;
  final String? nomeSegunda;
  final bool moeda;
  final double altura;
  final Color cor;
  final Color corSegunda;
  const GraficoColunas({
    super.key,
    required this.pontos,
    this.segunda,
    this.nomePrimeira,
    this.nomeSegunda,
    this.moeda = true,
    this.altura = 220,
    this.cor = Cores.verde,
    this.corSegunda = Cores.perigo,
  });

  @override
  Widget build(BuildContext context) {
    if (pontos.isEmpty || pontos.every((p) => p.valor == 0) && (segunda?.every((p) => p.valor == 0) ?? true)) {
      return SizedBox(height: altura, child: const Vazio('Sem dados no período.', icone: Icons.bar_chart));
    }
    final maximo = [...pontos, ...?segunda].map((p) => p.valor.toDouble()).fold<double>(0, math.max);
    final passo = (pontos.length / 12).ceil().clamp(1, 1000);
    final largura = (pontos.length > 40 ? 3.0 : pontos.length > 20 ? 6.0 : 14.0) / (segunda == null ? 1 : 1.6);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (segunda != null)
        Wrap(spacing: 14, children: [
          _Legenda(cor, nomePrimeira ?? ''),
          _Legenda(corSegunda, nomeSegunda ?? ''),
        ]),
      SizedBox(
        height: altura,
        child: Semantics(
          label: 'Gráfico de colunas: ${pontos.map((p) => '${p.rotulo} ${_eixo(p.valor, moeda)}').take(12).join(', ')}',
          child: BarChart(BarChartData(
            maxY: maximo <= 0 ? 1 : maximo * 1.12,
            gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => const FlLine(color: Color(0xFFE6EAE7), strokeWidth: 1)),
            borderData: FlBorderData(show: false),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                  '${pontos[g.x].rotulo}\n${_eixo(rod.toY, moeda)}',
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 64,
                  getTitlesWidget: (v, meta) => (v == meta.max)
                      ? const SizedBox.shrink()
                      : Text(_eixo(v, moeda), style: const TextStyle(fontSize: 10, color: Cores.textoSec)),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  getTitlesWidget: (v, meta) {
                    final i = v.toInt();
                    if (i < 0 || i >= pontos.length || i % passo != 0) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(pontos[i].rotulo, style: const TextStyle(fontSize: 10, color: Cores.textoSec)),
                    );
                  },
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < pontos.length; i++)
                BarChartGroupData(x: i, barsSpace: 2, barRods: [
                  BarChartRodData(
                      toY: pontos[i].valor.toDouble(),
                      color: cor,
                      width: largura,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                  if (segunda != null && i < segunda!.length)
                    BarChartRodData(
                        toY: segunda![i].valor.toDouble(),
                        color: corSegunda,
                        width: largura,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                ]),
            ],
          )),
        ),
      ),
    ]);
  }
}

/// Gráfico de linha (tendência).
class GraficoLinha extends StatelessWidget {
  final List<Ponto> pontos;
  final List<Ponto>? segunda;
  final String? nomePrimeira;
  final String? nomeSegunda;
  final bool moeda;
  final bool percentual;
  final double altura;
  final Color cor;
  final Color corSegunda;
  const GraficoLinha({
    super.key,
    required this.pontos,
    this.segunda,
    this.nomePrimeira,
    this.nomeSegunda,
    this.moeda = true,
    this.percentual = false,
    this.altura = 220,
    this.cor = Cores.azul,
    this.corSegunda = Cores.amarelo,
  });

  String _fmt(num v) => percentual ? Fmt.percentual(v / 100, casas: 0) : _eixo(v, moeda);

  @override
  Widget build(BuildContext context) {
    if (pontos.length < 2 || pontos.every((p) => p.valor == 0)) {
      return SizedBox(height: altura, child: const Vazio('Sem dados suficientes no período.', icone: Icons.show_chart));
    }
    final passo = (pontos.length / 10).ceil().clamp(1, 1000);
    final minimo = pontos.map((p) => p.valor.toDouble()).reduce(math.min);
    final grafico = SizedBox(
      height: altura,
      child: LineChart(LineChartData(
        minY: minimo < 0 ? minimo * 1.1 : 0,
        gridData: FlGridData(
            drawVerticalLine: false, getDrawingHorizontalLine: (_) => const FlLine(color: Color(0xFFE6EAE7), strokeWidth: 1)),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem('${pontos[s.x.toInt()].rotulo}\n${_fmt(s.y)}',
                    const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 64,
              getTitlesWidget: (v, meta) => (v == meta.max)
                  ? const SizedBox.shrink()
                  : Text(_fmt(v), style: const TextStyle(fontSize: 10, color: Cores.textoSec)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: 1,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (v != i || i < 0 || i >= pontos.length || i % passo != 0) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(pontos[i].rotulo, style: const TextStyle(fontSize: 10, color: Cores.textoSec)),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < pontos.length; i++) FlSpot(i.toDouble(), pontos[i].valor.toDouble())],
            isCurved: true,
            preventCurveOverShooting: true,
            color: cor,
            barWidth: 3,
            dotData: FlDotData(show: pontos.length <= 31),
            belowBarData: BarAreaData(show: segunda == null, color: cor.withValues(alpha: .10)),
          ),
          if (segunda != null)
            LineChartBarData(
              spots: [for (var i = 0; i < segunda!.length; i++) FlSpot(i.toDouble(), segunda![i].valor.toDouble())],
              isCurved: true,
              preventCurveOverShooting: true,
              color: corSegunda,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
            ),
        ],
      )),
    );
    if (segunda == null) return grafico;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 14, children: [_Legenda(cor, nomePrimeira ?? ''), _Legenda(corSegunda, nomeSegunda ?? '')]),
      grafico,
    ]);
  }
}

/// Rosca (participação) com legenda e percentuais.
class GraficoRosca extends StatelessWidget {
  final List<Ponto> pontos;
  final bool moeda;
  final double tamanho;
  const GraficoRosca({super.key, required this.pontos, this.moeda = true, this.tamanho = 170});

  @override
  Widget build(BuildContext context) {
    final validos = pontos.where((p) => p.valor > 0).toList();
    final total = validos.fold<num>(0, (s, p) => s + p.valor);
    if (total <= 0) return const Vazio('Sem dados no período.', icone: Icons.pie_chart_outline);
    final grafico = SizedBox(
      width: tamanho,
      height: tamanho,
      child: PieChart(PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: tamanho * .28,
        sections: [
          for (var i = 0; i < validos.length; i++)
            PieChartSectionData(
              value: validos[i].valor.toDouble(),
              color: Cores.serie[i % Cores.serie.length],
              radius: tamanho * .2,
              showTitle: false,
            ),
        ],
      )),
    );
    final legenda = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < validos.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: Cores.serie[i % Cores.serie.length], borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${validos[i].rotulo}: ${moeda ? Fmt.moeda(validos[i].valor) : Fmt.qtd(validos[i].valor)} (${Fmt.percentual(validos[i].valor / total, casas: 0)})',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ]),
        ),
    ]);
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 420) return Column(children: [grafico, const SizedBox(height: 10), legenda]);
      return Row(children: [grafico, const SizedBox(width: 18), Expanded(child: legenda)]);
    });
  }
}

/// Barras horizontais (rankings) — simples e legível, sem biblioteca.
class BarrasHorizontais extends StatelessWidget {
  final List<Ponto> pontos;
  final bool moeda;
  final Color cor;
  final String Function(Ponto)? detalhe;
  const BarrasHorizontais({super.key, required this.pontos, this.moeda = true, this.cor = Cores.verde, this.detalhe});

  @override
  Widget build(BuildContext context) {
    if (pontos.isEmpty) return const Vazio('Sem dados no período.', icone: Icons.leaderboard_outlined);
    final maximo = pontos.map((p) => p.valor).fold<num>(0, math.max);
    return Column(children: [
      for (var i = 0; i < pontos.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 24, child: Text('${i + 1}º', style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.textoSec, fontSize: 12))),
              Expanded(child: Text(pontos[i].rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              Text(detalhe?.call(pontos[i]) ?? (moeda ? Fmt.moeda(pontos[i].valor) : Fmt.qtd(pontos[i].valor)),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: maximo <= 0 ? 0 : pontos[i].valor / maximo,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFEDF0EE),
                  color: cor,
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}

class _Legenda extends StatelessWidget {
  final Color cor;
  final String texto;
  const _Legenda(this.cor, this.texto);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(texto, style: const TextStyle(fontSize: 12.5)),
      ]);
}
