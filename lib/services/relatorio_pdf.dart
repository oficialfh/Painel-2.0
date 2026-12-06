import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/relatorios.dart';
import '../data/repositorios.dart';
import '../models/enums.dart';
import '../models/modelos.dart';
import '../utils/formatters.dart';
import 'loja.dart';

/// Relatório gerencial em PDF (A4), com a logo e os dados da empresa.
/// Gerado a partir do período escolhido no Dashboard/Análise.
class RelatorioPdf {
  static const _verde = PdfColor.fromInt(0xFF1E6B3A);
  static const _azul = PdfColor.fromInt(0xFF174E7A);
  static const _cinza = PdfColor.fromInt(0xFF4A524C);
  static const _claro = PdfColor.fromInt(0xFFE7F4EC);
  static const _vermelho = PdfColor.fromInt(0xFFB42318);

  /// Remove caracteres fora da fonte padrão do PDF (Helvetica / Latin-1).
  static String t(String s) => s
      .replaceAll('▲', '+')
      .replaceAll('▼', '-')
      .replaceAll('•', '-')
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll(RegExp(r'[^\u0000-ÿ—–€]'), '');

  static Future<Uint8List> gerar(Loja loja, Periodo p, {Uint8List? logoPadrao, String titulo = 'Relatório gerencial'}) async {
    final cfg = await loja.config.carregar();
    final r = loja.relatorios;
    final ind = await r.indicadores(p);
    final ant = await r.indicadores(p.anterior);
    final formas = await r.porFormaPagamento(p);
    final status = await r.porStatusPagamento(p);
    final tipos = await r.porFormaVenda(p);
    final destinos = await r.saidasPorDestino(p);
    final top = await r.topProdutos(p, limite: 10);
    final clientes = await r.topClientes(p, limite: 10);
    final mensal = p.dias > 62 ? await r.mensal(p) : <Mensal>[];
    final alertas = await r.alertas(p);
    final contas = await loja.contas.resumo();
    final estoque = await loja.produtos.resumoEstoque();
    final baixos = (await loja.produtos.estoqueBaixo()).take(15).toList();
    final vencendo = (await loja.produtos.vencendo(loja.agora(), dias: cfg.alertaValidadeDias)).take(15).toList();
    final caixa = await loja.caixa.resumo(p);
    return montar(
      cfg: cfg,
      logo: cfg.logo ?? logoPadrao,
      periodo: p,
      titulo: titulo,
      emitidoEm: loja.agora(),
      emitidoPor: loja.sessao.usuario?.nome ?? '',
      ind: ind,
      ant: ant,
      formas: formas,
      status: status,
      tipos: tipos,
      destinos: destinos,
      top: top,
      clientes: clientes,
      mensal: mensal,
      alertas: alertas,
      contas: contas,
      estoque: estoque,
      baixos: baixos,
      vencendo: vencendo,
      caixa: caixa.saldo,
      retiradas: caixa.retiradasMercadoria,
    );
  }

  static Future<Uint8List> montar({
    required EmpresaConfig cfg,
    Uint8List? logo,
    required Periodo periodo,
    required String titulo,
    required DateTime emitidoEm,
    required String emitidoPor,
    required Indicadores ind,
    required Indicadores ant,
    required List<Serie> formas,
    required List<Serie> status,
    required List<Serie> tipos,
    required List<Serie> destinos,
    required List<Serie> top,
    required List<Serie> clientes,
    required List<Mensal> mensal,
    required List<Alerta> alertas,
    required Map<String, int> contas,
    required Map<String, num> estoque,
    required List<Produto> baixos,
    required List<Produto> vencendo,
    required int caixa,
    required int retiradas,
  }) async {
    final doc = pw.Document(title: t('$titulo — ${cfg.nome}'), author: t(cfg.nome));
    final imagem = logo == null ? null : pw.MemoryImage(logo);
    String varia(int a, int b) {
      if (b == 0) return '';
      final v = (a - b) / b;
      return ' (${v >= 0 ? '+' : '-'}${Fmt.percentual(v.abs())})';
    }

    pw.Widget cab(pw.Context c) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _verde, width: 2))),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            if (imagem != null) pw.SizedBox(width: 54, height: 54, child: pw.Image(imagem, fit: pw.BoxFit.contain)),
            if (imagem != null) pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(t(cfg.nome), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _verde)),
                if ((cfg.cnpj ?? '').isNotEmpty) pw.Text(t('CNPJ ${cfg.cnpj}'), style: const pw.TextStyle(fontSize: 8, color: _cinza)),
                if ((cfg.endereco ?? '').isNotEmpty || (cfg.telefone ?? '').isNotEmpty)
                  pw.Text(t([cfg.endereco, cfg.telefone].where((e) => (e ?? '').isNotEmpty).join(' · ')),
                      style: const pw.TextStyle(fontSize: 8, color: _cinza)),
              ]),
            ),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text(t(titulo), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _azul)),
              pw.Text(t('Período: ${periodo.rotulo}'), style: const pw.TextStyle(fontSize: 9)),
              pw.Text(t('${Fmt.data(periodo.inicio)} a ${Fmt.data(periodo.fim.subtract(const Duration(days: 1)))}'),
                  style: const pw.TextStyle(fontSize: 8, color: _cinza)),
            ]),
          ]),
        );

    pw.Widget rodape(pw.Context c) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400, width: .5))),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text(t('Emitido em ${Fmt.dataHora(emitidoEm)}${emitidoPor.isEmpty ? '' : ' por $emitidoPor'} · Painel 2.0'),
                    style: const pw.TextStyle(fontSize: 7, color: _cinza))),
            pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7, color: _cinza)),
          ]),
        );

    pw.Widget titulo2(String s) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12, bottom: 5),
          child: pw.Text(t(s), style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _verde)),
        );

    pw.Widget kpi(String r, String v, [String d = '']) => pw.Container(
          padding: const pw.EdgeInsets.all(7),
          decoration: pw.BoxDecoration(color: _claro, borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(t(r), style: const pw.TextStyle(fontSize: 7.5, color: _cinza)),
            pw.SizedBox(height: 2),
            pw.Text(t(v), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            if (d.isNotEmpty) pw.Text(t(d), style: const pw.TextStyle(fontSize: 7, color: _cinza)),
          ]),
        );

    pw.Widget tabela(List<String> cab, List<List<String>> linhas, {Set<int> direita = const {}}) {
      if (linhas.isEmpty) {
        return pw.Text('Sem registros no período.', style: const pw.TextStyle(fontSize: 8.5, color: _cinza));
      }
      return pw.TableHelper.fromTextArray(
        headers: cab.map(t).toList(),
        data: [for (final l in linhas) l.map(t).toList()],
        headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _verde),
        cellStyle: const pw.TextStyle(fontSize: 8),
        cellHeight: 16,
        oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF4F6F3)),
        cellAlignments: {for (final i in direita) i: pw.Alignment.centerRight},
        border: null,
      );
    }

    int soma(List<Serie> l) => l.fold(0, (s, e) => s + e.valor);
    String pct(int v, int tot) => tot == 0 ? '—' : Fmt.percentual(v / tot);
    final totF = soma(formas), totD = soma(destinos), totT = soma(tipos), totS = soma(status);

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
      header: cab,
      footer: rodape,
      build: (c) => [
        titulo2('Resumo do período'),
        pw.GridView(crossAxisCount: 4, childAspectRatio: .52, crossAxisSpacing: 6, mainAxisSpacing: 6, children: [
          kpi('Faturamento', Fmt.moeda(ind.faturamento), varia(ind.faturamento, ant.faturamento)),
          kpi('Vendas', '${ind.vendas}', varia(ind.vendas, ant.vendas)),
          kpi('Ticket médio', Fmt.moeda(ind.ticketMedio)),
          kpi('Lucro bruto (estimado)', Fmt.moeda(ind.lucroBruto), 'Margem ${Fmt.percentual(ind.margem)}'),
          kpi('Compras (fornecedores)', Fmt.moeda(ind.compras)),
          kpi('Pessoal (DP & RH)', Fmt.moeda(ind.pessoal)),
          kpi('Resultado (receita - compras - pessoal)', Fmt.moeda(ind.resultado)),
          kpi('Saldo do caixa no período', Fmt.moeda(caixa), 'Entradas - saídas em dinheiro/banco'),
          kpi('A receber em aberto', Fmt.moeda(contas['receber'] ?? 0), 'Vencido: ${Fmt.moeda(contas['receber_vencido'] ?? 0)}'),
          kpi('A pagar em aberto', Fmt.moeda(contas['pagar'] ?? 0), 'Vencido: ${Fmt.moeda(contas['pagar_vencido'] ?? 0)}'),
          kpi('Estoque (valor de custo)', Fmt.moeda(estoque['valor_custo'] ?? 0), '${estoque['itens'] ?? 0} produtos ativos'),
          kpi('Retiradas de mercadoria', Fmt.moeda(retiradas), 'Pró-labore em produtos'),
        ]),
        if (alertas.isNotEmpty) ...[
          titulo2('Pontos de atenção'),
          for (final a in alertas)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Container(
                  width: 6,
                  height: 6,
                  margin: const pw.EdgeInsets.only(top: 3, right: 6),
                  decoration: pw.BoxDecoration(
                      shape: pw.BoxShape.circle,
                      color: a.tipo == 'ruim' ? _vermelho : a.tipo == 'atencao' ? PdfColors.orange700 : _verde),
                ),
                pw.Expanded(
                    child: pw.RichText(
                        text: pw.TextSpan(children: [
                  pw.TextSpan(text: t('${a.titulo}: '), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                  pw.TextSpan(text: t(a.texto), style: const pw.TextStyle(fontSize: 8.5)),
                ]))),
              ]),
            ),
        ],
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              titulo2('Entradas por forma de pagamento'),
              tabela(['Forma', 'Valor', '%'],
                  [for (final s in formas) [rotulo(formasPagamentoVenda, s.rotulo), Fmt.moeda(s.valor), pct(s.valor, totF)]],
                  direita: {1, 2}),
            ]),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              titulo2('Saídas por destino'),
              tabela(['Destino', 'Valor', '%'],
                  [for (final s in destinos) [rotulo(destinosSaida, s.rotulo), Fmt.moeda(s.valor), pct(s.valor, totD)]],
                  direita: {1, 2}),
            ]),
          ),
        ]),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              titulo2('Status de pagamento das vendas'),
              tabela(['Status', 'Vendas', 'Valor', '%'], [
                for (final s in status) [rotulo(statusPagamento, s.rotulo), '${s.quantidade}', Fmt.moeda(s.valor), pct(s.valor, totS)]
              ], direita: {1, 2, 3}),
            ]),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              titulo2('Vendas por tipo (forma de venda)'),
              tabela(['Tipo', 'Valor', '%'], [
                for (final s in tipos)
                  [s.rotulo == 'nao_informado' ? 'Não informado' : rotulo(formasVenda, s.rotulo), Fmt.moeda(s.valor), pct(s.valor, totT)]
              ], direita: {1, 2}),
            ]),
          ),
        ]),
        if (mensal.isNotEmpty) ...[
          titulo2('Evolução mensal'),
          tabela(['Mês', 'Receita', 'Vendas', 'Ticket', 'Compras', 'Pessoal', 'Resultado'], [
            for (final m in mensal)
              [
                Fmt.mesAnoCurto(m.mes),
                Fmt.moeda(m.receita),
                '${m.vendas}',
                Fmt.moeda(m.ticket),
                Fmt.moeda(m.compras),
                Fmt.moeda(m.pessoal),
                Fmt.moeda(m.resultado),
              ]
          ], direita: {1, 2, 3, 4, 5, 6}),
        ],
        titulo2('Produtos mais vendidos'),
        tabela(['#', 'Produto', 'Quantidade', 'Receita'],
            [for (var i = 0; i < top.length; i++) ['${i + 1}', top[i].rotulo, Fmt.qtd(top[i].quantidade), Fmt.moeda(top[i].valor)]],
            direita: {2, 3}),
        if (clientes.isNotEmpty) ...[
          titulo2('Clientes que mais compraram'),
          tabela(['#', 'Cliente', 'Compras', 'Total'],
              [for (var i = 0; i < clientes.length; i++) ['${i + 1}', clientes[i].rotulo, '${clientes[i].quantidade}', Fmt.moeda(clientes[i].valor)]],
              direita: {2, 3}),
        ],
        titulo2('Estoque: reposição e validades'),
        tabela(['Produto', 'Tipo', 'Em estoque', 'Mínimo'], [
          for (final b in baixos) [b.nome, rotulo(formasVenda, b.formaVenda), Fmt.qtd(b.quantidade), Fmt.qtd(b.estoqueMinimo)]
        ], direita: {2, 3}),
        if (vencendo.isNotEmpty) ...[
          pw.SizedBox(height: 6),
          tabela(['Produto', 'Validade', 'Dias', 'Em estoque'], [
            for (final v in vencendo)
              [v.nome, v.dataValidade == null ? '—' : Fmt.data(v.dataValidade!), '${v.diasParaVencer(emitidoEm) ?? '—'}', Fmt.qtd(v.quantidade)]
          ], direita: {2, 3}),
        ],
        pw.SizedBox(height: 14),
        pw.Text(
            t('Observação: o lucro bruto é estimado pelo custo cadastrado de cada produto. Vendas importadas da planilha sem custo informado não entram no lucro.'),
            style: const pw.TextStyle(fontSize: 7, color: _cinza)),
      ],
    ));
    return doc.save();
  }
}
