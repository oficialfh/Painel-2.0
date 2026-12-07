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

class _Painel {
  final Indicadores ind;
  final Indicadores ant;
  final List<Serie> dias;
  final List<Mensal> meses;
  final List<Serie> formas;
  final List<Serie> destinos;
  final List<Serie> top;
  final Map<String, int> contas;
  final List<Conta> receber;
  final List<Conta> pagar;
  final Map<String, num> estoque;
  final List<Produto> baixos;
  final List<Produto> vencendo;
  final EmpresaConfig cfg;
  final int saldoCaixa;
  final bool caixaAberto;
  final int recompra;
  const _Painel(this.ind, this.ant, this.dias, this.meses, this.formas, this.destinos, this.top, this.contas, this.receber,
      this.pagar, this.estoque, this.baixos, this.vencendo, this.cfg, this.saldoCaixa, this.caixaAberto, this.recompra);
}

/// Dashboard: visão profissional de toda a operação no período escolhido
/// (finanças, caixa, estoque, prazos e validades) e relatório em PDF.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Periodo _periodo;

  @override
  void initState() {
    super.initState();
    final h = context.read<Loja>().agora();
    _periodo = Periodo.mes(h.year, h.month);
  }

  Future<_Painel> _carregar(Loja loja) async {
    final r = loja.relatorios;
    final cfg = await loja.config.carregar();
    final longo = _periodo.dias > 62;
    final receber = await loja.contas.listar(tipo: 'receber');
    final pagar = await loja.contas.listar(tipo: 'pagar');
    final caixa = await loja.caixa.resumo(_periodo);
    return _Painel(
      await r.indicadores(_periodo),
      await r.indicadores(_periodo.anterior),
      longo ? const [] : await r.porDia(_periodo),
      longo ? await r.mensal(_periodo) : const [],
      await r.porFormaPagamento(_periodo),
      await r.saidasPorDestino(_periodo),
      await r.topProdutos(_periodo, limite: 6),
      await loja.contas.resumo(),
      receber.take(6).toList(),
      pagar.take(6).toList(),
      await loja.produtos.resumoEstoque(),
      (await loja.produtos.estoqueBaixo()).take(8).toList(),
      (await loja.produtos.vencendo(loja.agora(), dias: cfg.alertaValidadeDias)).take(8).toList(),
      cfg,
      caixa.saldo,
      await loja.caixa.sessaoAberta() != null,
      loja.sessao.pode('clientes') ? (await loja.clientes.listar(situacao: 'recompra', diasRecompra: cfg.diasRecompra)).length : 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Column(children: [
      CabecalhoPagina('Dashboard', subtitulo: 'Visão geral da operação · ${_periodo.rotulo}', acoes: [
        SeletorPeriodo(
            periodo: _periodo,
            hoje: loja.agora(),
            historico: loja.relatorios.historicoCompleto,
            aoMudar: (p) => setState(() => _periodo = p)),
        if (loja.sessao.pode('dashboard')) BotaoPdf(periodo: _periodo, titulo: 'Relatório gerencial'),
      ]),
      Expanded(
        child: Dados<_Painel>(
          chave: (loja.versao, _periodo.inicio, _periodo.fim),
          carregar: () => _carregar(loja),
          construir: (context, d) => _conteudo(context, loja, d),
        ),
      ),
    ]);
  }

  Widget _conteudo(BuildContext context, Loja loja, _Painel d) {
    final i = d.ind, a = d.ant;
    final hoje = loja.agora();
    final meta = d.cfg.metaMensal;
    final ehMes = _periodo.inicio.day == 1 && _periodo.dias >= 28 && _periodo.dias <= 31;
    final pontosDia = [for (final s in d.dias) Ponto(s.rotulo.substring(8, 10), s.valor)];
    return Rolavel(children: [
      // Avisos do dia
      _Avisos(d: d, hoje: hoje),
      Grade(larguraMinima: 200, children: [
        Kpi(rotulo: 'Faturamento', valor: Fmt.moeda(i.faturamento), icone: Icons.payments_outlined, variacao: variacao(i.faturamento, a.faturamento)),
        Kpi(rotulo: 'Vendas', valor: '${i.vendas}', icone: Icons.shopping_bag_outlined, cor: Cores.azul, variacao: variacao(i.vendas, a.vendas),
            detalhe: '${i.diasComVenda} dias com venda'),
        Kpi(rotulo: 'Ticket médio', valor: Fmt.moeda(i.ticketMedio), icone: Icons.receipt_outlined, cor: Cores.serie[2],
            variacao: variacao(i.ticketMedio, a.ticketMedio)),
        Kpi(rotulo: 'Lucro bruto estimado', valor: Fmt.moeda(i.lucroBruto), icone: Icons.trending_up, cor: Cores.serie[4],
            detalhe: 'Margem ${Fmt.percentual(i.margem)}'),
        Kpi(rotulo: 'Saldo do caixa (entradas − saídas)', valor: Fmt.moeda(d.saldoCaixa), icone: Icons.account_balance_wallet_outlined,
            cor: d.saldoCaixa >= 0 ? Cores.verde : Cores.perigo, detalhe: 'Saídas: ${Fmt.moeda(i.saidas)}'),
        Kpi(rotulo: 'A receber em aberto', valor: Fmt.moeda(d.contas['receber'] ?? 0), icone: Icons.call_received, cor: Cores.azul,
            detalhe: 'Vencido: ${Fmt.moeda(d.contas['receber_vencido'] ?? 0)}'),
        Kpi(rotulo: 'A pagar em aberto', valor: Fmt.moeda(d.contas['pagar'] ?? 0), icone: Icons.call_made, cor: Cores.serie[3],
            detalhe: 'Vencido: ${Fmt.moeda(d.contas['pagar_vencido'] ?? 0)}'),
        Kpi(rotulo: 'Estoque (valor de custo)', valor: Fmt.moeda(d.estoque['valor_custo'] ?? 0), icone: Icons.inventory_2_outlined,
            cor: Cores.serie[5], detalhe: '${d.estoque['itens'] ?? 0} produtos · ${d.estoque['baixos'] ?? 0} para repor'),
      ]),
      if (meta > 0 && ehMes)
        Secao(
          titulo: 'Meta do mês',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${Fmt.moeda(i.faturamento)} de ${Fmt.moeda(meta)} (${Fmt.percentual(i.faturamento / meta, casas: 0)})',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                  value: (i.faturamento / meta).clamp(0, 1).toDouble(), minHeight: 12, color: Cores.verde, backgroundColor: Cores.okFundo),
            ),
          ]),
        ),
      Secao(
        titulo: d.meses.isNotEmpty ? 'Receita × compras por mês' : 'Faturamento por dia',
        child: d.meses.isNotEmpty
            ? GraficoColunas(
                pontos: [for (final m in d.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.receita)],
                segunda: [for (final m in d.meses) Ponto(Fmt.mesAnoCurto(m.mes), m.compras)],
                nomePrimeira: 'Receita',
                nomeSegunda: 'Compras (fornecedores)',
              )
            : GraficoColunas(pontos: pontosDia),
      ),
      LayoutBuilder(builder: (context, c) {
        final lado = c.maxWidth >= 900;
        final formas = Secao(
          titulo: 'Entradas por forma de pagamento',
          child: GraficoRosca(pontos: [for (final s in d.formas) Ponto(rotulo(formasPagamentoVenda, s.rotulo), s.valor)]),
        );
        final destinos = Secao(
          titulo: 'Saídas por destino',
          child: GraficoRosca(pontos: [for (final s in d.destinos) Ponto(rotulo({...destinosSaida, ...destinosInternos}, s.rotulo), s.valor)]),
        );
        if (!lado) return Column(children: [formas, const SizedBox(height: 12), destinos]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: formas),
          const SizedBox(width: 12),
          Expanded(child: destinos),
        ]);
      }),
      LayoutBuilder(builder: (context, c) {
        final lado = c.maxWidth >= 900;
        final top = Secao(
          titulo: 'Produtos mais vendidos',
          child: BarrasHorizontais(pontos: [for (final s in d.top) Ponto(s.rotulo, s.valor)]),
        );
        final prazos = Secao(
          titulo: 'Prazos: contas em aberto',
          ajuda: 'Próximos vencimentos (a receber e a pagar)',
          child: Column(children: [
            if (d.receber.isEmpty && d.pagar.isEmpty) const Vazio('Nenhuma conta em aberto.', icone: Icons.event_available),
            for (final c in [...d.receber, ...d.pagar]..sort((x, y) => x.vencimento.compareTo(y.vencimento)))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(c.tipo == 'receber' ? Icons.call_received : Icons.call_made,
                    color: c.tipo == 'receber' ? Cores.azul : Cores.serie[3]),
                title: Text(c.descricao, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${c.tipo == 'receber' ? 'Receber' : 'Pagar'} · vence ${Fmt.data(c.vencimento)}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(Fmt.moeda(c.saldo), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Selo(c.situacao(hoje), tipo: Selo.tipoDaSituacao(c.situacao(hoje))),
                ]),
              ),
          ]),
        );
        if (!lado) return Column(children: [top, const SizedBox(height: 12), prazos]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: top),
          const SizedBox(width: 12),
          Expanded(child: prazos),
        ]);
      }),
      LayoutBuilder(builder: (context, c) {
        final lado = c.maxWidth >= 900;
        final repor = Secao(
          titulo: 'Estoque para repor',
          child: d.baixos.isEmpty
              ? const Vazio('Nenhum produto abaixo do mínimo.', icone: Icons.check_circle_outline)
              : Column(children: [
                  for (final p in d.baixos)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Miniatura(p.foto, tamanho: 36),
                      title: Text(p.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${rotulo(formasVenda, p.formaVenda)} · mínimo ${Fmt.qtd(p.estoqueMinimo)}'),
                      trailing: Selo('${Fmt.qtd(p.quantidade)} em estoque', tipo: p.quantidade <= 0 ? 'perigo' : 'atencao'),
                    ),
                ]),
        );
        final validade = Secao(
          titulo: 'Validades (próximos ${d.cfg.alertaValidadeDias} dias)',
          child: d.vencendo.isEmpty
              ? const Vazio('Nenhum produto vencendo.', icone: Icons.check_circle_outline)
              : Column(children: [
                  for (final p in d.vencendo)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Miniatura(p.foto, tamanho: 36),
                      title: Text(p.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('Validade ${Fmt.data(p.dataValidade!)} · ${Fmt.qtd(p.quantidade)} em estoque'),
                      trailing: Builder(builder: (_) {
                        final dias = p.diasParaVencer(hoje) ?? 0;
                        return Selo(dias < 0 ? 'Vencido' : dias == 0 ? 'Vence hoje' : '$dias dias', tipo: 'perigo');
                      }),
                    ),
                ]),
        );
        if (!lado) return Column(children: [repor, const SizedBox(height: 12), validade]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: repor),
          const SizedBox(width: 12),
          Expanded(child: validade),
        ]);
      }),
    ]);
  }
}

class _Avisos extends StatelessWidget {
  final _Painel d;
  final DateTime hoje;
  const _Avisos({required this.d, required this.hoje});

  @override
  Widget build(BuildContext context) {
    final avisos = <(String, String, IconData)>[];
    final c = d.contas;
    if ((c['pagar_vencido'] ?? 0) > 0) avisos.add(('perigo', 'Contas a pagar vencidas: ${Fmt.moeda(c['pagar_vencido']!)}', Icons.warning_amber));
    if ((c['receber_vencido'] ?? 0) > 0) {
      avisos.add(('atencao', 'Clientes com pagamento atrasado: ${Fmt.moeda(c['receber_vencido']!)}', Icons.schedule));
    }
    if ((c['pagar_hoje'] ?? 0) > 0) avisos.add(('atencao', 'Vence hoje (pagar): ${Fmt.moeda(c['pagar_hoje']!)}', Icons.today));
    if ((c['receber_hoje'] ?? 0) > 0) avisos.add(('info', 'Vence hoje (receber): ${Fmt.moeda(c['receber_hoje']!)}', Icons.today));
    final baixos = (d.estoque['baixos'] ?? 0).toInt();
    if (baixos > 0) avisos.add(('atencao', '$baixos produtos no estoque mínimo ou abaixo', Icons.inventory));
    if (d.vencendo.isNotEmpty) avisos.add(('atencao', '${d.vencendo.length} produtos perto da validade', Icons.event_busy));
    if (d.recompra > 0) {
      avisos.add(('info', '${d.recompra} clientes sem comprar há ${d.cfg.diasRecompra} dias (aviso de recompra em Clientes)', Icons.replay));
    }
    final inc = (d.estoque['incompletos'] ?? 0).toInt();
    if (inc > 0) avisos.add(('info', '$inc produtos importados com cadastro incompleto (custo/tipo/foto)', Icons.edit_note));
    if (!d.caixaAberto && context.read<Loja>().sessao.pode('caixa', editar)) {
      avisos.add(('info', 'Seu caixa está fechado. Abra em Caixa › Caixa do dia para vender.', Icons.lock_clock));
    }
    if (avisos.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (tipo, texto, icone) in avisos)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: switch (tipo) { 'perigo' => Cores.perigoFundo, 'atencao' => Cores.alertaFundo, _ => Cores.azulFundo },
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: switch (tipo) { 'perigo' => Cores.perigoBorda, 'atencao' => Cores.alertaBorda, _ => const Color(0xFFA9C4E0) }),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, size: 18, color: switch (tipo) { 'perigo' => Cores.perigoTexto, 'atencao' => Cores.alerta, _ => Cores.azul }),
            const SizedBox(width: 6),
            Flexible(child: Text(texto, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ]),
        ),
    ]);
  }
}
