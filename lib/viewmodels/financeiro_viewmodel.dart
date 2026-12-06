import 'package:flutter/foundation.dart';

import '../data/financeiro_repository.dart';

enum Periodo { hoje, seteDias, trintaDias }

const Map<Periodo, String> nomesPeriodo = {
  Periodo.hoje: 'Hoje',
  Periodo.seteDias: '7 dias',
  Periodo.trintaDias: '30 dias',
};

/// Dashboard Financeiro (pedido do colaborador na rodada 1; evolução do RF07).
class FinanceiroViewModel extends ChangeNotifier {
  final FinanceiroRepository repo;
  final DateTime Function() agora;

  FinanceiroViewModel(this.repo, {DateTime Function()? agora})
      : agora = agora ?? DateTime.now;

  Periodo periodo = Periodo.seteDias;
  bool carregando = false;
  IndicadoresFinanceiros? indicadores;
  List<ValorPorChave> porDia = [];
  List<ValorPorChave> porPagamento = [];
  List<ValorPorChave> maisVendidos = [];

  /// Intervalo [inicio, fim) do período escolhido, contando o dia de hoje.
  (DateTime, DateTime) intervalo() {
    final a = agora();
    final fim = DateTime(a.year, a.month, a.day).add(const Duration(days: 1));
    final dias = switch (periodo) {
      Periodo.hoje => 1,
      Periodo.seteDias => 7,
      Periodo.trintaDias => 30,
    };
    return (fim.subtract(Duration(days: dias)), fim);
  }

  Future<void> escolher(Periodo p) async {
    periodo = p;
    await carregar();
  }

  Future<void> carregar() async {
    carregando = true;
    notifyListeners();
    final (ini, fim) = intervalo();
    indicadores = await repo.indicadores(ini, fim);
    final dias = await repo.vendasPorDia(ini, fim);
    // Preenche dias sem venda com zero, para o gráfico mostrar a sequência real.
    final mapa = {for (final d in dias) d.chave: d};
    porDia = [
      for (var d = ini; d.isBefore(fim); d = d.add(const Duration(days: 1)))
        mapa[_iso(d)] ?? ValorPorChave(_iso(d), 0, 0),
    ];
    porPagamento = await repo.porFormaPagamento(ini, fim);
    maisVendidos = await repo.maisVendidos(ini, fim);
    carregando = false;
    notifyListeners();
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
