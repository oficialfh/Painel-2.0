import 'package:sqflite/sqflite.dart';

import '../models/modelos.dart';
import '../utils/formatters.dart';

int _n(Object? v) => v == null ? 0 : (v as num).round();

/// Indicadores do período (Dashboard, Análise da loja e relatório PDF).
class Indicadores {
  final int faturamento;
  final int vendas;
  final int lucroBruto;
  final int descontos;
  final int entradas;
  final int saidas;
  final int compras;
  final int pessoal;
  final int retiradas;
  final int aReceberAberto;
  final int maiorVenda;
  final int diasComVenda;
  final int clientesIdentificados;
  final int clientesRecorrentes;

  const Indicadores({
    this.faturamento = 0,
    this.vendas = 0,
    this.lucroBruto = 0,
    this.descontos = 0,
    this.entradas = 0,
    this.saidas = 0,
    this.compras = 0,
    this.pessoal = 0,
    this.retiradas = 0,
    this.aReceberAberto = 0,
    this.maiorVenda = 0,
    this.diasComVenda = 0,
    this.clientesIdentificados = 0,
    this.clientesRecorrentes = 0,
  });

  int get ticketMedio => vendas == 0 ? 0 : (faturamento / vendas).round();
  double get margem => faturamento == 0 ? 0 : lucroBruto / faturamento;
  int get resultado => faturamento - compras - pessoal;
  double get margemSobreCompras => faturamento == 0 ? 0 : (faturamento - compras) / faturamento;
  int get saldo => entradas - saidas;
}

class Serie {
  final String rotulo;
  final int valor;
  final int quantidade;
  const Serie(this.rotulo, this.valor, [this.quantidade = 0]);
}

class Mensal {
  final DateTime mes;
  final int receita;
  final int compras;
  final int pessoal;
  final int vendas;
  const Mensal(this.mes, this.receita, this.compras, this.pessoal, this.vendas);
  int get resultado => receita - compras - pessoal;
  int get ticket => vendas == 0 ? 0 : (receita / vendas).round();
}

class Alerta {
  final String tipo; // ruim | atencao | bom
  final String titulo;
  final String texto;
  const Alerta(this.tipo, this.titulo, this.texto);
}

class RelatorioRepository {
  final Database db;
  final DateTime Function() agora;
  RelatorioRepository(this.db, this.agora);

  static const String _vendaOk = "status = 'concluida'";
  static final RegExp _generico = RegExp(
      r'^(VIZINH[OA]S?|CLIENTE|CONSUMIDOR|N[AÃ]O INFORMADO|SEM NOME|-|\.)$', caseSensitive: false);

  Future<Indicadores> indicadores(Periodo p) async {
    final v = await db.rawQuery('''
      SELECT COUNT(*) AS n, COALESCE(SUM(valor_total),0) AS fat, COALESCE(SUM(lucro_total),0) AS lucro,
             COALESCE(SUM(desconto),0) AS desc, COALESCE(MAX(valor_total),0) AS maior,
             COUNT(DISTINCT substr(data_hora,1,10)) AS dias
      FROM venda WHERE $_vendaOk AND data_hora >= ? AND data_hora < ?
    ''', p.args);
    final m = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN tipo='entrada' AND destino NOT IN ('suprimento') THEN valor END),0) AS ent,
        COALESCE(SUM(CASE WHEN tipo='saida' AND destino NOT IN ('sangria') THEN valor END),0) AS sai,
        COALESCE(SUM(CASE WHEN tipo='saida' AND destino='fornecedor' THEN valor END),0) AS comp,
        COALESCE(SUM(CASE WHEN tipo='saida' AND destino='dp_rh' THEN valor END),0) AS pes,
        COALESCE(SUM(CASE WHEN tipo='saida' AND forma_pagamento='caixa_estoque' THEN valor END),0) AS ret
      FROM movimento_caixa WHERE data_hora >= ? AND data_hora < ?
    ''', p.args);
    final rec = await db.rawQuery(
        "SELECT COALESCE(SUM(valor - valor_pago),0) AS r FROM conta WHERE tipo='receber' AND status='aberta'");
    final cli = await db.rawQuery('''
      SELECT COUNT(*) AS ident, COALESCE(SUM(CASE WHEN n >= 3 THEN 1 ELSE 0 END),0) AS rec FROM (
        SELECT id_cliente, COUNT(*) AS n FROM venda
        WHERE $_vendaOk AND id_cliente IS NOT NULL AND data_hora >= ? AND data_hora < ? GROUP BY id_cliente)
    ''', p.args);
    return Indicadores(
      faturamento: _n(v.first['fat']),
      vendas: _n(v.first['n']),
      lucroBruto: _n(v.first['lucro']),
      descontos: _n(v.first['desc']),
      maiorVenda: _n(v.first['maior']),
      diasComVenda: _n(v.first['dias']),
      entradas: _n(m.first['ent']),
      saidas: _n(m.first['sai']),
      compras: _n(m.first['comp']),
      pessoal: _n(m.first['pes']),
      retiradas: _n(m.first['ret']),
      aReceberAberto: _n(rec.first['r']),
      clientesIdentificados: _n(cli.first['ident']),
      clientesRecorrentes: _n(cli.first['rec']),
    );
  }

  /// Faturamento por dia, com todos os dias do período (zerados quando não há venda).
  Future<List<Serie>> porDia(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT substr(data_hora,1,10) AS d, SUM(valor_total) AS v, COUNT(*) AS n FROM venda
      WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? GROUP BY d
    ''', p.args);
    final mapa = {for (final m in r) m['d'] as String: m};
    final out = <Serie>[];
    for (var d = p.inicio; d.isBefore(p.fim) && out.length < 400; d = DateTime(d.year, d.month, d.day + 1)) {
      final k = Fmt.iso(d);
      out.add(Serie(k, _n(mapa[k]?['v']), _n(mapa[k]?['n'])));
    }
    return out;
  }

  /// Receita por forma de pagamento (partes do misto contadas separadamente).
  Future<List<Serie>> porFormaPagamento(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT forma, SUM(valor) AS v, COUNT(*) AS n FROM (
        SELECT v.forma_pagamento AS forma, v.valor_total AS valor FROM venda v
          WHERE v.$_vendaOk AND v.forma_pagamento <> 'misto' AND v.data_hora >= ? AND v.data_hora < ?
        UNION ALL
        SELECT vp.forma, vp.valor FROM venda_pagamento vp JOIN venda v ON v.id_venda = vp.id_venda
          WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ?)
      GROUP BY forma ORDER BY v DESC
    ''', [...p.args, ...p.args]);
    return r.map((m) => Serie(m['forma'] as String, _n(m['v']), _n(m['n']))).toList();
  }

  Future<List<Serie>> porStatusPagamento(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT status_pagamento AS s, SUM(valor_total) AS v, COUNT(*) AS n FROM venda
      WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? GROUP BY s ORDER BY v DESC
    ''', p.args);
    return r.map((m) => Serie(m['s'] as String, _n(m['v']), _n(m['n']))).toList();
  }

  Future<List<Serie>> porFormaVenda(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT i.forma_venda AS f, SUM(i.subtotal) AS v, COUNT(*) AS n FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda
      WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ? GROUP BY f ORDER BY v DESC
    ''', p.args);
    return r.map((m) => Serie(m['f'] as String, _n(m['v']), _n(m['n']))).toList();
  }

  Future<List<Serie>> porEspecie(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(pr.especie, 'nao_informado') AS e, SUM(i.subtotal) AS v, COUNT(*) AS n FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda LEFT JOIN produto pr ON pr.id_produto = i.id_produto
      WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ? GROUP BY e ORDER BY v DESC
    ''', p.args);
    return r.map((m) => Serie(m['e'] as String, _n(m['v']), _n(m['n']))).toList();
  }

  Future<List<Serie>> porCategoria(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(pr.subcategoria, pr.categoria, 'outros') AS c, SUM(i.subtotal) AS v, COUNT(*) AS n FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda LEFT JOIN produto pr ON pr.id_produto = i.id_produto
      WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ? GROUP BY c ORDER BY v DESC LIMIT 14
    ''', p.args);
    return r.map((m) => Serie(m['c'] as String, _n(m['v']), _n(m['n']))).toList();
  }

  Future<List<Serie>> topProdutos(Periodo p, {int limite = 10}) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(pr.nome, i.descricao) AS nome, SUM(i.subtotal) AS v, SUM(i.quantidade) AS q FROM item_venda i
      JOIN venda v ON v.id_venda = i.id_venda LEFT JOIN produto pr ON pr.id_produto = i.id_produto
      WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ?
      GROUP BY COALESCE(i.id_produto, i.descricao) ORDER BY v DESC LIMIT ?
    ''', [...p.args, limite]);
    return r.map((m) => Serie(m['nome'] as String, _n(m['v']), _n(m['q']))).toList();
  }

  /// Maiores clientes identificados (nomes genéricos como "Vizinha" ficam de fora).
  Future<List<Serie>> topClientes(Periodo p, {int limite = 10}) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(c.nome, v.nome_cliente_livre) AS nome, SUM(v.valor_total) AS t, COUNT(*) AS n FROM venda v
      LEFT JOIN cliente c ON c.id_cliente = v.id_cliente
      WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ?
        AND COALESCE(c.nome, v.nome_cliente_livre) IS NOT NULL
      GROUP BY upper(COALESCE(c.nome, v.nome_cliente_livre)) ORDER BY t DESC LIMIT ?
    ''', [...p.args, limite * 3]);
    return r
        .where((m) => !_generico.hasMatch((m['nome'] as String).trim()))
        .take(limite)
        .map((m) => Serie(m['nome'] as String, _n(m['t']), _n(m['n'])))
        .toList();
  }

  Future<List<Serie>> fornecedoresPagos(Periodo p, {int limite = 10}) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(f.nome, m.descricao) AS nome, SUM(m.valor) AS t, COUNT(*) AS n FROM movimento_caixa m
      LEFT JOIN fornecedor f ON f.id_fornecedor = m.id_fornecedor
      WHERE m.tipo = 'saida' AND m.destino = 'fornecedor' AND m.data_hora >= ? AND m.data_hora < ?
      GROUP BY COALESCE(m.id_fornecedor, m.descricao) ORDER BY t DESC LIMIT ?
    ''', [...p.args, limite]);
    return r.map((m) => Serie(m['nome'] as String, _n(m['t']), _n(m['n']))).toList();
  }

  Future<List<Serie>> saidasPorDestino(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT COALESCE(destino,'outros') AS d, SUM(valor) AS t, COUNT(*) AS n FROM movimento_caixa
      WHERE tipo = 'saida' AND destino NOT IN ('sangria') AND data_hora >= ? AND data_hora < ?
      GROUP BY d ORDER BY t DESC
    ''', p.args);
    return r.map((m) => Serie(m['d'] as String, _n(m['t']), _n(m['n']))).toList();
  }

  /// Receita média por dia da semana (Seg..Dom), dividida pelos dias do calendário.
  Future<List<Serie>> porDiaSemana(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT CAST(strftime('%w', data_hora) AS INTEGER) AS w, SUM(valor_total) AS v FROM venda
      WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? GROUP BY w
    ''', p.args);
    final total = {for (final m in r) _n(m['w']): _n(m['v'])};
    final contagem = List<int>.filled(7, 0);
    for (var d = p.inicio; d.isBefore(p.fim); d = DateTime(d.year, d.month, d.day + 1)) {
      contagem[d.weekday % 7]++;
    }
    // weekday%7: domingo = 0 (igual ao %w do SQLite)
    return List.generate(7, (i) {
      final w = (i + 1) % 7; // Seg=1 ... Dom=0
      final c = contagem[w];
      return Serie(Fmt.diasSemana[i], c == 0 ? 0 : ((total[w] ?? 0) / c).round(), total[w] ?? 0);
    });
  }

  Future<List<Serie>> porHora(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT CAST(substr(data_hora,12,2) AS INTEGER) AS h, SUM(valor_total) AS v, COUNT(*) AS n FROM venda
      WHERE $_vendaOk AND sem_hora = 0 AND data_hora >= ? AND data_hora < ? GROUP BY h ORDER BY h
    ''', p.args);
    return r.map((m) => Serie('${_n(m['h'])}h', _n(m['v']), _n(m['n']))).toList();
  }

  static const List<(String, int, int?)> faixas = [
    ('até 10', 0, 1000), ('10–20', 1000, 2000), ('20–30', 2000, 3000), ('30–50', 3000, 5000),
    ('50–100', 5000, 10000), ('100–200', 10000, 20000), ('200+', 20000, null),
  ];

  Future<List<Serie>> porFaixaValor(Periodo p) async {
    final out = <Serie>[];
    for (final (nome, de, ate) in faixas) {
      final r = await db.rawQuery('''
        SELECT COUNT(*) AS n, COALESCE(SUM(valor_total),0) AS v FROM venda
        WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? AND valor_total >= ? ${ate == null ? '' : 'AND valor_total < ?'}
      ''', [...p.args, de, if (ate != null) ate]);
      out.add(Serie(nome, _n(r.first['v']), _n(r.first['n'])));
    }
    return out;
  }

  Future<List<Mensal>> mensal(Periodo p) async {
    final v = await db.rawQuery('''
      SELECT substr(data_hora,1,7) AS m, SUM(valor_total) AS r, COUNT(*) AS n FROM venda
      WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? GROUP BY m
    ''', p.args);
    final s = await db.rawQuery('''
      SELECT substr(data_hora,1,7) AS m,
        SUM(CASE WHEN destino='fornecedor' THEN valor ELSE 0 END) AS c,
        SUM(CASE WHEN destino='dp_rh' THEN valor ELSE 0 END) AS pe
      FROM movimento_caixa WHERE tipo='saida' AND data_hora >= ? AND data_hora < ? GROUP BY m
    ''', p.args);
    final rv = {for (final m in v) m['m'] as String: m};
    final rs = {for (final m in s) m['m'] as String: m};
    final out = <Mensal>[];
    for (var d = DateTime(p.inicio.year, p.inicio.month); d.isBefore(p.fim); d = DateTime(d.year, d.month + 1)) {
      final k = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
      out.add(Mensal(d, _n(rv[k]?['r']), _n(rs[k]?['c']), _n(rs[k]?['pe']), _n(rv[k]?['n'])));
    }
    return out;
  }

  /// Participação de cada forma de pagamento por mês (aaaa-mm → forma → valor).
  Future<Map<String, Map<String, int>>> formasPorMes(Periodo p) async {
    final r = await db.rawQuery('''
      SELECT m, forma, SUM(valor) AS v FROM (
        SELECT substr(v.data_hora,1,7) AS m, v.forma_pagamento AS forma, v.valor_total AS valor FROM venda v
          WHERE v.$_vendaOk AND v.forma_pagamento <> 'misto' AND v.data_hora >= ? AND v.data_hora < ?
        UNION ALL
        SELECT substr(v.data_hora,1,7), vp.forma, vp.valor FROM venda_pagamento vp JOIN venda v ON v.id_venda = vp.id_venda
          WHERE v.$_vendaOk AND v.data_hora >= ? AND v.data_hora < ?)
      GROUP BY m, forma ORDER BY m
    ''', [...p.args, ...p.args]);
    final out = <String, Map<String, int>>{};
    for (final x in r) {
      out.putIfAbsent(x['m'] as String, () => {})[x['forma'] as String] = _n(x['v']);
    }
    return out;
  }

  /// Mês com primeira e última venda registradas (para "todo o histórico").
  Future<Periodo> historicoCompleto() async {
    final r = await db.rawQuery('SELECT MIN(data_hora) AS a, MAX(data_hora) AS b FROM venda');
    final hoje = agora();
    final a = r.first['a'] == null ? DateTime(hoje.year, hoje.month) : DateTime.parse(r.first['a'] as String);
    final b = r.first['b'] == null ? hoje : DateTime.parse(r.first['b'] as String);
    final fim = b.isAfter(hoje) ? b : hoje;
    return Periodo(DateTime(a.year, a.month), Fmt.inicioDoDia(fim).add(const Duration(days: 1)), 'Todo o histórico');
  }

  /// Os 6 pontos de atenção automáticos da Análise da loja.
  Future<List<Alerta>> alertas(Periodo p) async {
    final dias = await porDia(p);
    final hojeIso = Fmt.iso(agora());
    final validos = dias.where((d) => d.rotulo.compareTo(hojeIso) <= 0).toList();
    final semVenda = validos.where((d) => d.valor == 0).length;
    var maior = 0, atual = 0, inicioMaior = '', fimMaior = '', inicioAtual = '';
    for (final d in validos) {
      if (d.valor == 0) {
        if (atual == 0) inicioAtual = d.rotulo;
        atual++;
        if (atual > maior) {
          maior = atual;
          inicioMaior = inicioAtual;
          fimMaior = d.rotulo;
        }
      } else {
        atual = 0;
      }
    }
    String dm(String iso) => iso.length >= 10 ? '${iso.substring(8, 10)}/${iso.substring(5, 7)}' : iso;
    final meses = await mensal(p);
    final semCompras = meses.where((m) => m.receita > 0 && m.compras == 0).map((m) => Fmt.mesAnoCurto(m.mes)).toList();
    final vendasR = await db.rawQuery(
        "SELECT valor_total FROM venda WHERE $_vendaOk AND data_hora >= ? AND data_hora < ? ORDER BY valor_total DESC",
        p.args);
    final valores = vendasR.map((m) => _n(m['valor_total'])).toList();
    final totalV = valores.fold<int>(0, (s, v) => s + v);
    final top10 = valores.take((valores.length / 10).ceil()).fold<int>(0, (s, v) => s + v);
    final cheios = meses.where((m) => m.receita > 0).toList();
    final semana = await porDiaSemana(p);
    final out = <Alerta>[];
    out.add(semVenda == 0
        ? const Alerta('bom', 'Dados', 'Todos os dias do período têm vendas registradas.')
        : Alerta('ruim', 'Dados',
            '$semVenda dias sem nenhuma venda. Maior sequência: ${dm(inicioMaior)} a ${dm(fimMaior)} ($maior dias). Confirme se a loja fechou ou se faltam lançamentos.'));
    out.add(semCompras.isEmpty
        ? const Alerta('bom', 'Compras', 'Todos os meses com venda têm compras registradas.')
        : Alerta('atencao', 'Compras',
            'Meses sem compras registradas: ${semCompras.join(', ')}. O resultado desses meses aparece inflado.'));
    if (totalV > 0) {
      out.add(Alerta('atencao', 'Concentração',
          '10% das vendas (as maiores) geram ${Fmt.percentual(top10 / totalV, casas: 0)} da receita.'));
    }
    if (cheios.length >= 2) {
      final melhor = cheios.reduce((a, b) => a.receita >= b.receita ? a : b);
      final pior = cheios.reduce((a, b) => a.receita <= b.receita ? a : b);
      out.add(Alerta('bom', 'Melhor mês',
          '${Fmt.mesAnoCurto(melhor.mes)} com ${Fmt.moeda(melhor.receita)}. O mais fraco foi ${Fmt.mesAnoCurto(pior.mes)}, com ${Fmt.moeda(pior.receita)}.'));
    }
    if (semana.any((s) => s.valor > 0)) {
      final mx = semana.reduce((a, b) => a.valor >= b.valor ? a : b);
      final mn = semana.reduce((a, b) => a.valor <= b.valor ? a : b);
      out.add(Alerta('bom', 'Semana',
          '${mx.rotulo} é o melhor dia (média ${Fmt.moeda(mx.valor)}). ${mn.rotulo} é o mais fraco (${Fmt.moeda(mn.valor)}).'));
    }
    if (cheios.length >= 3) {
      final ult = cheios[cheios.length - 2], ant = cheios[cheios.length - 3];
      if (ant.receita > 0) {
        final g = ult.receita / ant.receita - 1;
        out.add(Alerta(g >= 0 ? 'bom' : 'atencao', 'Tendência',
            '${Fmt.mesAnoCurto(ult.mes)} teve ${g >= 0 ? '+' : ''}${Fmt.percentual(g)} de receita sobre ${Fmt.mesAnoCurto(ant.mes)}.'));
      }
    }
    return out;
  }
}
