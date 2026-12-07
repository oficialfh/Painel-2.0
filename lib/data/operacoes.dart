import 'package:sqflite/sqflite.dart';

import '../models/enums.dart';
import '../models/modelos.dart';
import '../services/sessao.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import 'repositorios.dart';

// ===================================================================== VENDAS
class ParteMisto {
  final String forma;
  final int valor;
  const ParteMisto(this.forma, this.valor);
}

/// Registro de vendas (PDV e importação). Venda, itens, baixa de estoque,
/// lançamento no livro caixa e conta a receber são gravados juntos.
class VendaService {
  final Database db;
  final Sessao sessao;
  final DateTime Function() agora;
  final ProdutoRepository produtos;
  final ConfigRepository config;
  VendaService(this.db, this.sessao, this.agora, this.produtos, this.config);

  Future<int?> caixaAbertoDoUsuario() async {
    final id = sessao.idUsuario;
    if (id == null) return null;
    final r = await db.query('caixa_sessao',
        columns: ['id_caixa'], where: "id_usuario = ? AND status = 'aberto'", whereArgs: [id], limit: 1);
    return r.isEmpty ? null : r.first['id_caixa'] as int;
  }

  static String statusPadrao(String forma) => forma == 'ag_pagamento' ? 'aguardando' : 'finalizado';

  Future<Venda> registrar({
    required List<ItemVenda> itens,
    required String formaPagamento,
    String? statusPagamento,
    int desconto = 0,
    int? idCliente,
    String? nomeCliente,
    String? nomeClienteLivre,
    List<ParteMisto> partesMisto = const [],
    DateTime? vencimentoReceber,
    String? observacao,
    DateTime? quando,
    bool semHora = false,
    String origem = 'app',
    bool exigirCaixaAberto = true,
    int? idVendedor,
  }) async {
    sessao.exigir('caixa');
    final vendedor = idVendedor ?? sessao.idUsuario;
    if (vendedor != sessao.idUsuario) {
      if (!sessao.master) throw RegraException('Só o administrador pode registrar venda em nome de outro vendedor.');
      final u = await db.query('usuarios', columns: ['ativo'], where: 'id_usuario = ?', whereArgs: [vendedor], limit: 1);
      if (u.isEmpty || u.first['ativo'] != 1) throw RegraException('Vendedor inválido ou desativado.');
    }
    final validos = itens.where((i) => i.quantidade > 0).toList();
    if (validos.isEmpty) throw RegraException('Adicione pelo menos um produto à venda.');
    if (!formasPagamentoVenda.containsKey(formaPagamento)) throw RegraException('Forma de pagamento inválida.');
    final status = statusPagamento ?? statusPadrao(formaPagamento);
    if (!_statusValidos.contains(status)) throw RegraException('Status de pagamento inválido.');
    if (desconto < 0) throw RegraException('Desconto inválido.');
    final bruto = validos.fold<int>(0, (s, i) => s + i.subtotal);
    if (desconto > bruto) throw RegraException('O desconto não pode ser maior que o total.');
    if (origem == 'app' && desconto > 0 && !sessao.master) {
      final cfg = await config.carregar();
      if (bruto > 0 && desconto / bruto * 100 > cfg.limiteDescontoVendedor + 0.001) {
        throw RegraException('Desconto acima do limite do seu perfil (${cfg.limiteDescontoVendedor.toStringAsFixed(0)}%). Peça ao administrador.');
      }
    }
    final total = bruto - desconto;
    if (formaPagamento == 'misto') {
      if (partesMisto.length < 2) throw RegraException('No pagamento misto, informe pelo menos duas formas.');
      if (partesMisto.any((p) => p.valor <= 0 || !formasParteMisto.contains(p.forma))) {
        throw RegraException('Cada parte do pagamento misto precisa de forma e valor.');
      }
      final soma = partesMisto.fold<int>(0, (s, p) => s + p.valor);
      if (soma != total) throw RegraException('A soma das partes (${Fmt.moeda(soma)}) deve ser igual ao total (${Fmt.moeda(total)}).');
    }
    if (status == 'em_debito' && idCliente == null && (nomeClienteLivre ?? '').trim().isEmpty) {
      throw RegraException('Venda em débito (fiado) precisa de um cliente.');
    }
    int? idCaixa;
    if (origem == 'app') {
      idCaixa = await caixaAbertoDoUsuario();
      if (exigirCaixaAberto && idCaixa == null) throw RegraException('Abra o caixa antes de vender (Caixa › Caixa do dia).');
    }
    final momento = quando ?? agora();
    final lucro = validos.fold<int>(0, (s, i) => s + i.lucro) - desconto;

    return db.transaction<Venda>((txn) async {
      final idVenda = await txn.insert('venda', {
        'data_hora': momento.toIso8601String(),
        'sem_hora': semHora ? 1 : 0,
        'forma_pagamento': formaPagamento,
        'status_pagamento': status,
        'valor_bruto': bruto,
        'desconto': desconto,
        'valor_total': total,
        'lucro_total': lucro,
        'id_cliente': idCliente,
        'nome_cliente_livre': nomeClienteLivre,
        'id_usuario': vendedor,
        'id_caixa': idCaixa,
        'origem': origem,
        'observacao': observacao,
      });
      for (final i in validos) {
        await txn.insert('item_venda', {
          'id_venda': idVenda,
          'id_produto': i.idProduto,
          'descricao': i.descricao,
          'forma_venda': i.formaVenda,
          'quantidade': i.quantidade,
          'preco_unitario': i.precoUnitario,
          'custo_unitario': i.custoUnitario,
          'subtotal': i.subtotal,
        });
        // O histórico importado não mexe no estoque atual.
        if (i.idProduto != null && origem == 'app') {
          await produtos.movimentar(txn, i.idProduto!, 'venda', -i.quantidade,
              custo: i.custoUnitario, motivo: 'Venda #$idVenda', origem: 'venda', idOrigem: idVenda, quando: momento);
        }
      }
      final partes = formaPagamento == 'misto' ? partesMisto : [ParteMisto(formaPagamento, total)];
      if (formaPagamento == 'misto') {
        for (final p in partes) {
          await txn.insert('venda_pagamento', {'id_venda': idVenda, 'forma': p.forma, 'valor': p.valor});
        }
      }
      if (total > 0) {
        if (status == 'finalizado') {
          for (final p in partes) {
            await txn.insert('movimento_caixa', {
              'tipo': 'entrada',
              'valor': p.valor,
              'descricao': 'Venda #$idVenda',
              'forma_pagamento': p.forma,
              'destino': 'venda',
              'data_hora': momento.toIso8601String(),
              'id_venda': idVenda,
              'id_caixa': idCaixa,
              'id_usuario': sessao.idUsuario,
              'origem': origem,
            });
          }
        } else {
          final quem = nomeCliente ?? nomeClienteLivre ?? 'cliente';
          final venc = vencimentoReceber ?? (status == 'em_debito' ? momento.add(const Duration(days: 30)) : momento);
          await txn.insert('conta', {
            'tipo': 'receber',
            'descricao': '${status == 'em_debito' ? 'Fiado' : 'Aguardando pagamento'} — venda #$idVenda ($quem)',
            'id_cliente': idCliente,
            'destino': 'venda',
            'valor': total,
            'vencimento': Fmt.iso(venc),
            'forma_prevista': formaPagamento,
            'origem': 'venda',
            'id_origem': idVenda,
            'criado_em': momento.toIso8601String(),
          });
        }
      }
      return Venda(
        id: idVenda,
        dataHora: momento,
        formaPagamento: formaPagamento,
        statusPagamento: status,
        valorBruto: bruto,
        desconto: desconto,
        valorTotal: total,
        lucroTotal: lucro,
        idCliente: idCliente,
        nomeCliente: nomeCliente ?? nomeClienteLivre,
        itens: validos,
      );
    });
  }

  static const List<String> _statusValidos = ['finalizado', 'aguardando', 'em_debito'];

  /// Cancelamento: não apaga a venda. Devolve o estoque, estorna o caixa e
  /// cancela as contas a receber em aberto. Só o administrador master.
  Future<void> cancelar(int idVenda, String motivo) async {
    sessao.exigirMaster();
    if (motivo.trim().isEmpty) throw RegraException('Informe o motivo do cancelamento.');
    await db.transaction((txn) async {
      final v = await txn.query('venda', where: 'id_venda = ?', whereArgs: [idVenda], limit: 1);
      if (v.isEmpty || v.first['status'] == 'cancelada') return;
      final app = v.first['origem'] == 'app';
      for (final i in await txn.query('item_venda', where: 'id_venda = ?', whereArgs: [idVenda])) {
        if (i['id_produto'] != null && app) {
          await produtos.movimentar(txn, i['id_produto'] as int, 'cancelamento', (i['quantidade'] as num).toDouble(),
              custo: (i['custo_unitario'] as num).toInt(), motivo: 'Cancelamento venda #$idVenda', origem: 'venda', idOrigem: idVenda);
        }
      }
      final entradas = await txn.rawQuery(
          "SELECT forma_pagamento, SUM(valor) AS v FROM movimento_caixa WHERE id_venda = ? AND tipo = 'entrada' GROUP BY forma_pagamento",
          [idVenda]);
      for (final e in entradas) {
        await txn.insert('movimento_caixa', {
          'tipo': 'saida',
          'valor': e['v'],
          'descricao': 'Estorno venda #$idVenda',
          'forma_pagamento': e['forma_pagamento'],
          'destino': 'estorno',
          'data_hora': agora().toIso8601String(),
          'id_venda': idVenda,
          'id_usuario': sessao.idUsuario,
          'observacao': motivo.trim(),
        });
      }
      await txn.update('conta', {'status': 'cancelada'},
          where: "origem = 'venda' AND id_origem = ? AND status = 'aberta'", whereArgs: [idVenda]);
      await txn.update('venda', {'status': 'cancelada', 'observacao': 'Cancelada: ${motivo.trim()}'},
          where: 'id_venda = ?', whereArgs: [idVenda]);
      await txn.insert('auditoria', {
        'id_usuario': sessao.idUsuario,
        'acao': 'cancelamento',
        'detalhe': 'Cancelou a venda #$idVenda: $motivo',
        'data_hora': agora().toIso8601String(),
      });
    });
  }

  Future<List<Map<String, Object?>>> itens(int idVenda) =>
      db.query('item_venda', where: 'id_venda = ?', whereArgs: [idVenda]);

  Future<List<Map<String, Object?>>> listar(Periodo periodo, {String texto = '', int limite = 500}) {
    final t = texto.trim();
    return db.rawQuery('''
      SELECT v.*, COALESCE(c.nome, v.nome_cliente_livre) AS nome_cliente, u.nome AS usuario,
        (SELECT GROUP_CONCAT(i.descricao, ', ') FROM item_venda i WHERE i.id_venda = v.id_venda) AS produtos
      FROM venda v LEFT JOIN cliente c ON c.id_cliente = v.id_cliente
      LEFT JOIN usuarios u ON u.id_usuario = v.id_usuario
      WHERE v.data_hora >= ? AND v.data_hora < ?
      ${t.isEmpty ? '' : "AND (COALESCE(c.nome, v.nome_cliente_livre, '') LIKE ? OR EXISTS (SELECT 1 FROM item_venda i WHERE i.id_venda = v.id_venda AND i.descricao LIKE ?))"}
      ORDER BY v.data_hora DESC, v.id_venda DESC LIMIT ?
    ''', [...periodo.args, if (t.isNotEmpty) ...['%$t%', '%$t%'], limite]);
  }
}

// ====================================================================== CAIXA
class ResumoCaixa {
  final int entradas;
  final int saidas;
  final int retiradasMercadoria;
  const ResumoCaixa(this.entradas, this.saidas, this.retiradasMercadoria);
  int get saldo => entradas - saidas;
}

class CaixaRepository {
  final Database db;
  final Sessao sessao;
  final DateTime Function() agora;
  final ProdutoRepository produtos;
  final ConfigRepository config;
  CaixaRepository(this.db, this.sessao, this.agora, this.produtos, this.config);

  Future<Map<String, Object?>?> sessaoAberta() async {
    final id = sessao.idUsuario;
    if (id == null) return null;
    final r = await db.query('caixa_sessao', where: "id_usuario = ? AND status = 'aberto'", whereArgs: [id], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  Future<int> abrir(int valorInicial) async {
    sessao.exigir('caixa');
    if (valorInicial < 0) throw RegraException('O fundo de troco não pode ser negativo.');
    if (await sessaoAberta() != null) throw RegraException('Você já tem um caixa aberto.');
    return db.insert('caixa_sessao', {
      'id_usuario': sessao.idUsuario,
      'abertura': agora().toIso8601String(),
      'valor_inicial': valorInicial,
    });
  }

  /// Valor esperado em DINHEIRO na gaveta: fundo + entradas em dinheiro
  /// + suprimentos − sangrias − saídas em dinheiro da sessão.
  Future<Map<String, int>> resumoSessao(int idCaixa) async {
    final s = (await db.query('caixa_sessao', where: 'id_caixa = ?', whereArgs: [idCaixa])).first;
    final r = await db.rawQuery('''
      SELECT forma_pagamento, tipo, destino, SUM(valor) AS v FROM movimento_caixa
      WHERE id_caixa = ? GROUP BY forma_pagamento, tipo, destino
    ''', [idCaixa]);
    final out = <String, int>{'inicial': (s['valor_inicial'] as num).toInt()};
    var dinheiro = out['inicial']!;
    for (final m in r) {
      final v = (m['v'] as num).toInt();
      final chave = '${m['tipo']}_${m['forma_pagamento']}';
      out[chave] = (out[chave] ?? 0) + v;
      if (m['destino'] == 'sangria') out['sangrias'] = (out['sangrias'] ?? 0) + v;
      if (m['destino'] == 'suprimento') out['suprimentos'] = (out['suprimentos'] ?? 0) + v;
      if (m['forma_pagamento'] == 'dinheiro') dinheiro += m['tipo'] == 'entrada' ? v : -v;
    }
    out['esperado_dinheiro'] = dinheiro;
    final vendas = await db.rawQuery(
        "SELECT COUNT(*) AS n, COALESCE(SUM(valor_total),0) AS t FROM venda WHERE id_caixa = ? AND status = 'concluida'", [idCaixa]);
    out['vendas_qtd'] = (vendas.first['n'] as num).toInt();
    out['vendas_total'] = (vendas.first['t'] as num).toInt();
    return out;
  }

  /// Fechamento cego: o operador informa quanto contou em dinheiro.
  Future<Map<String, int>> fechar(int valorContado) async {
    sessao.exigir('caixa');
    final s = await sessaoAberta();
    if (s == null) throw RegraException('Não há caixa aberto.');
    final id = s['id_caixa'] as int;
    final resumo = await resumoSessao(id);
    final esperado = resumo['esperado_dinheiro']!;
    await db.update(
        'caixa_sessao',
        {
          'fechamento': agora().toIso8601String(),
          'valor_contado': valorContado,
          'valor_esperado': esperado,
          'diferenca': valorContado - esperado,
          'status': 'fechado',
        },
        where: 'id_caixa = ?',
        whereArgs: [id]);
    return {...resumo, 'contado': valorContado, 'diferenca': valorContado - esperado};
  }

  Future<List<Map<String, Object?>>> historicoSessoes({int limite = 60}) => db.rawQuery('''
      SELECT c.*, u.nome AS usuario FROM caixa_sessao c LEFT JOIN usuarios u ON u.id_usuario = c.id_usuario
      ORDER BY c.abertura DESC LIMIT ?
    ''', [limite]);

  Future<void> sangriaOuSuprimento({required bool sangria, required int valor, required String motivo}) async {
    sessao.exigir('caixa');
    if (valor <= 0) throw RegraException('Informe um valor maior que zero.');
    final e = Validadores.texto(motivo, campo: 'o motivo', max: Validadores.maxDescricao);
    if (e != null) throw RegraException(e);
    final s = await sessaoAberta();
    if (s == null) throw RegraException('Abra o caixa primeiro.');
    await db.insert('movimento_caixa', {
      'tipo': sangria ? 'saida' : 'entrada',
      'valor': valor,
      'descricao': '${sangria ? 'Sangria' : 'Suprimento'}: ${motivo.trim()}',
      'forma_pagamento': 'dinheiro',
      'destino': sangria ? 'sangria' : 'suprimento',
      'data_hora': agora().toIso8601String(),
      'id_caixa': s['id_caixa'],
      'id_usuario': sessao.idUsuario,
    });
  }

  /// Sangrias com valor, motivo, data/hora, quem fez e se o dinheiro voltou
  /// para o caixa (devolução registrada como suprimento vinculado).
  Future<List<Map<String, Object?>>> sangrias({int? idCaixa, int limite = 200}) => db.rawQuery('''
      SELECT s.id_movimento, s.valor, s.descricao, s.data_hora, s.id_caixa, u.nome AS usuario,
        COALESCE((SELECT SUM(d.valor) FROM movimento_caixa d WHERE d.id_referencia = s.id_movimento AND d.destino = 'suprimento'), 0) AS devolvido,
        (SELECT MAX(d.data_hora) FROM movimento_caixa d WHERE d.id_referencia = s.id_movimento AND d.destino = 'suprimento') AS devolvido_em
      FROM movimento_caixa s LEFT JOIN usuarios u ON u.id_usuario = s.id_usuario
      WHERE s.destino = 'sangria' ${idCaixa == null ? '' : 'AND s.id_caixa = ?'}
      ORDER BY s.data_hora DESC LIMIT ?
    ''', [if (idCaixa != null) idCaixa, limite]);

  /// Devolve ao caixa (total ou parte) o dinheiro de uma sangria.
  Future<void> devolverSangria(int idSangria, {int? valor}) async {
    sessao.exigir('caixa');
    final s = await sessaoAberta();
    if (s == null) throw RegraException('Abra o caixa para registrar a devolução.');
    final r = await db.rawQuery('''
      SELECT m.valor, m.descricao,
        COALESCE((SELECT SUM(d.valor) FROM movimento_caixa d WHERE d.id_referencia = m.id_movimento AND d.destino = 'suprimento'), 0) AS devolvido
      FROM movimento_caixa m WHERE m.id_movimento = ? AND m.destino = 'sangria'
    ''', [idSangria]);
    if (r.isEmpty) throw RegraException('Sangria não encontrada.');
    final pendente = (r.first['valor'] as int) - (r.first['devolvido'] as int);
    final v = valor ?? pendente;
    if (pendente <= 0) throw RegraException('Esta sangria já foi devolvida.');
    if (v <= 0 || v > pendente) throw RegraException('Informe um valor de até ${Fmt.moeda(pendente)}.');
    var desc = 'Devolução de sangria #$idSangria';
    if (desc.length > 120) desc = desc.substring(0, 120);
    await db.insert('movimento_caixa', {
      'tipo': 'entrada',
      'valor': v,
      'descricao': desc,
      'forma_pagamento': 'dinheiro',
      'destino': 'suprimento',
      'data_hora': agora().toIso8601String(),
      'id_caixa': s['id_caixa'],
      'id_usuario': sessao.idUsuario,
      'id_referencia': idSangria,
    });
  }

  /// Vendas da sessão por forma de pagamento (inclui Ag. pagamento e as
  /// partes do pagamento misto) e o total vendido.
  Future<Map<String, int>> vendasPorForma(int idCaixa) async {
    final r = await db.rawQuery('''
      SELECT forma, SUM(valor) AS v FROM (
        SELECT forma_pagamento AS forma, valor_total AS valor FROM venda
          WHERE id_caixa = ? AND status = 'concluida' AND forma_pagamento <> 'misto'
        UNION ALL
        SELECT vp.forma, vp.valor FROM venda_pagamento vp JOIN venda v ON v.id_venda = vp.id_venda
          WHERE v.id_caixa = ? AND v.status = 'concluida')
      GROUP BY forma
    ''', [idCaixa, idCaixa]);
    final out = <String, int>{for (final x in r) x['forma'] as String: (x['v'] as num).toInt()};
    out['total'] = out.values.fold(0, (a, b) => a + b);
    return out;
  }

  /// Saída do livro caixa (coluna SAÍDA da planilha).
  Future<int> lancarSaida({
    required int valor,
    required String destino,
    required String formaPagamento,
    required String descricao,
    int? idFornecedor,
    DateTime? quando,
    String origem = 'app',
    String modulo = 'caixa',
  }) async {
    sessao.exigir(modulo);
    if (valor <= 0) throw RegraException('O valor deve ser maior que zero.');
    if (!destinosSaida.containsKey(destino)) throw RegraException('Escolha o destino da saída.');
    if (!formasPagamentoSaida.containsKey(formaPagamento)) throw RegraException('Escolha a forma de pagamento.');
    final e = Validadores.texto(descricao, campo: 'a descrição', max: Validadores.maxDescricao);
    if (e != null) throw RegraException(e);
    final s = modulo == 'caixa' ? await sessaoAberta() : null;
    return db.insert('movimento_caixa', {
      'tipo': 'saida',
      'valor': valor,
      'descricao': descricao.trim(),
      'forma_pagamento': formaPagamento,
      'destino': destino,
      'data_hora': (quando ?? agora()).toIso8601String(),
      'id_caixa': s?['id_caixa'],
      'id_fornecedor': idFornecedor,
      'id_usuario': sessao.idUsuario,
      'origem': origem,
    });
  }

  /// Entrada avulsa (não é venda).
  Future<int> lancarEntrada({required int valor, required String formaPagamento, required String descricao}) async {
    sessao.exigir('caixa');
    if (valor <= 0) throw RegraException('O valor deve ser maior que zero.');
    final e = Validadores.texto(descricao, campo: 'a descrição', max: Validadores.maxDescricao);
    if (e != null) throw RegraException(e);
    final s = await sessaoAberta();
    return db.insert('movimento_caixa', {
      'tipo': 'entrada',
      'valor': valor,
      'descricao': descricao.trim(),
      'forma_pagamento': formaPagamento,
      'destino': 'outros',
      'data_hora': agora().toIso8601String(),
      'id_caixa': s?['id_caixa'],
      'id_usuario': sessao.idUsuario,
    });
  }

  /// Retirada de mercadoria para consumo próprio (Pró-labore + Caixa/Estoque):
  /// baixa o estoque e registra a retirada pelo custo (ou venda), sem tirar
  /// dinheiro da gaveta.
  Future<int> retirarMercadoria({required List<({int idProduto, double quantidade})> itens, required String descricao}) async {
    sessao.exigir('caixa');
    if (itens.isEmpty || itens.any((i) => i.quantidade <= 0)) throw RegraException('Escolha os produtos e as quantidades.');
    final e = Validadores.texto(descricao, campo: 'a descrição', max: Validadores.maxDescricao);
    if (e != null) throw RegraException(e);
    final cfg = await config.carregar();
    return db.transaction((txn) async {
      var total = 0;
      final nomes = <String>[];
      for (final i in itens) {
        final p = (await txn.query('produto', where: 'id_produto = ?', whereArgs: [i.idProduto])).first;
        final unit = (cfg.retiradaPor == 'venda' ? p['preco_venda'] : p['preco_custo']) as int;
        total += (unit * i.quantidade).round();
        nomes.add('${Fmt.qtd(i.quantidade)} ${p['nome']}');
        await produtos.movimentar(txn, i.idProduto, 'retirada', -i.quantidade,
            custo: (p['preco_custo'] as num).toInt(), motivo: descricao.trim(), origem: 'retirada');
      }
      final desc = '${descricao.trim()} — ${nomes.join(', ')}';
      return txn.insert('movimento_caixa', {
        'tipo': 'saida',
        'valor': total <= 0 ? 1 : total,
        'descricao': desc.length > 120 ? desc.substring(0, 120) : desc,
        'forma_pagamento': 'caixa_estoque',
        'destino': 'pro_labore',
        'data_hora': agora().toIso8601String(),
        'id_usuario': sessao.idUsuario,
      });
    });
  }

  /// Livro caixa do período (espelho da planilha).
  Future<List<Map<String, Object?>>> livro(Periodo periodo, {String? tipo, String texto = ''}) {
    final t = texto.trim();
    return db.rawQuery('''
      SELECT m.*, COALESCE(c.nome, v.nome_cliente_livre) AS nome_cliente, c.telefone,
        (SELECT GROUP_CONCAT(i.descricao, ', ') FROM item_venda i WHERE i.id_venda = m.id_venda) AS produtos,
        (SELECT GROUP_CONCAT(DISTINCT i.forma_venda) FROM item_venda i WHERE i.id_venda = m.id_venda) AS formas_venda,
        v.status_pagamento, f.nome AS fornecedor
      FROM movimento_caixa m
      LEFT JOIN venda v ON v.id_venda = m.id_venda
      LEFT JOIN cliente c ON c.id_cliente = v.id_cliente
      LEFT JOIN fornecedor f ON f.id_fornecedor = m.id_fornecedor
      WHERE m.data_hora >= ? AND m.data_hora < ?
      ${tipo == null ? '' : 'AND m.tipo = ?'}
      ${t.isEmpty ? '' : "AND (m.descricao LIKE ? OR COALESCE(c.nome, v.nome_cliente_livre, '') LIKE ?)"}
      ORDER BY m.data_hora DESC, m.id_movimento DESC LIMIT 2000
    ''', [...periodo.args, if (tipo != null) tipo, if (t.isNotEmpty) ...['%$t%', '%$t%']]);
  }

  Future<ResumoCaixa> resumo(Periodo periodo) async {
    final r = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN tipo = 'entrada' THEN valor END), 0) AS entradas,
        COALESCE(SUM(CASE WHEN tipo = 'saida' AND forma_pagamento <> 'caixa_estoque' THEN valor END), 0) AS saidas,
        COALESCE(SUM(CASE WHEN tipo = 'saida' AND forma_pagamento = 'caixa_estoque' THEN valor END), 0) AS retiradas
      FROM movimento_caixa WHERE data_hora >= ? AND data_hora < ?
    ''', periodo.args);
    return ResumoCaixa((r.first['entradas'] as num).toInt(), (r.first['saidas'] as num).toInt(),
        (r.first['retiradas'] as num).toInt());
  }
}

// ===================================================================== CONTAS
class ContaRepository {
  final Database db;
  final Sessao sessao;
  final DateTime Function() agora;
  ContaRepository(this.db, this.sessao, this.agora);

  Future<List<int>> criar({
    required String tipo,
    required String descricao,
    required int valor,
    required DateTime vencimento,
    int parcelas = 1,
    int intervaloDias = 30,
    bool mensal = true,
    int? idCliente,
    int? idFornecedor,
    String? destino,
    String? formaPrevista,
    bool recorrente = false,
    int mesesRecorrencia = 12,
  }) async {
    sessao.exigir('contas');
    if (!['pagar', 'receber'].contains(tipo)) throw RegraException('Tipo de conta inválido.');
    if (valor <= 0) throw RegraException('O valor deve ser maior que zero.');
    final e = Validadores.texto(descricao, campo: 'a descrição', max: Validadores.maxDescricao);
    if (e != null) throw RegraException(e);
    if (parcelas < 1 || parcelas > 60) throw RegraException('Parcelas entre 1 e 60.');
    final n = recorrente ? mesesRecorrencia : parcelas;
    final ids = <int>[];
    await db.transaction((txn) async {
      final base = recorrente ? valor : valor ~/ parcelas;
      for (var p = 0; p < n; p++) {
        final v = recorrente ? valor : (p == parcelas - 1 ? valor - base * (parcelas - 1) : base);
        final venc = (mensal || recorrente)
            ? DateTime(vencimento.year, vencimento.month + p, vencimento.day)
            : vencimento.add(Duration(days: intervaloDias * p));
        ids.add(await txn.insert('conta', {
          'tipo': tipo,
          'descricao': descricao.trim(),
          'id_cliente': idCliente,
          'id_fornecedor': idFornecedor,
          'destino': destino,
          'valor': v,
          'vencimento': Fmt.iso(venc),
          'parcela': (!recorrente && parcelas > 1) ? '${p + 1}/$parcelas' : null,
          'forma_prevista': formaPrevista,
          'recorrente': recorrente ? 1 : 0,
          'origem': 'manual',
          'criado_em': agora().toIso8601String(),
        }));
      }
    });
    return ids;
  }

  /// [situacao]: abertas | vencidas | hoje | pagas | todas
  Future<List<Conta>> listar({required String tipo, String situacao = 'abertas', Periodo? periodo, String texto = ''}) async {
    final where = <String>['c.tipo = ?'];
    final args = <Object>[tipo];
    final hoje = Fmt.iso(agora());
    switch (situacao) {
      case 'abertas':
        where.add("c.status = 'aberta'");
      case 'vencidas':
        where.add("c.status = 'aberta' AND c.vencimento < ?");
        args.add(hoje);
      case 'hoje':
        where.add("c.status = 'aberta' AND c.vencimento = ?");
        args.add(hoje);
      case 'pagas':
        where.add("c.status = 'paga'");
    }
    if (periodo != null) {
      where.add('c.vencimento >= ? AND c.vencimento < ?');
      args..add(Fmt.iso(periodo.inicio))..add(Fmt.iso(periodo.fim));
    }
    final t = texto.trim();
    if (t.isNotEmpty) {
      where.add("(c.descricao LIKE ? OR COALESCE(cl.nome, f.nome, '') LIKE ?)");
      args..add('%$t%')..add('%$t%');
    }
    final r = await db.rawQuery('''
      SELECT c.*, COALESCE(cl.nome, f.nome) AS nome_pessoa FROM conta c
      LEFT JOIN cliente cl ON cl.id_cliente = c.id_cliente
      LEFT JOIN fornecedor f ON f.id_fornecedor = c.id_fornecedor
      WHERE ${where.join(' AND ')} ORDER BY c.vencimento, c.id_conta LIMIT 1000
    ''', args);
    return r.map(Conta.fromMap).toList();
  }

  /// Baixa total ou parcial. Gera o lançamento no livro caixa e, se a conta
  /// veio de uma venda e foi quitada, marca a venda como Finalizado.
  Future<void> baixar(int idConta, {required int valor, required String formaPagamento, DateTime? data, int juros = 0}) async {
    sessao.exigir('contas');
    if (valor <= 0) throw RegraException('Informe o valor pago.');
    await db.transaction((txn) async {
      final r = await txn.query('conta', where: 'id_conta = ?', whereArgs: [idConta], limit: 1);
      if (r.isEmpty) throw RegraException('Conta não encontrada.');
      final c = Conta.fromMap(r.first);
      if (c.status != 'aberta') throw RegraException('Esta conta não está em aberto.');
      final pagoParaConta = valor - juros < 0 ? 0 : valor - juros;
      if (pagoParaConta > c.saldo) throw RegraException('O valor é maior que o saldo da conta (${Fmt.moeda(c.saldo)}).');
      final novoPago = c.valorPago + pagoParaConta;
      final quitada = novoPago >= c.valor;
      final quando = data ?? agora();
      await txn.update(
          'conta',
          {'valor_pago': novoPago, if (quitada) 'status': 'paga', if (quitada) 'data_pagamento': Fmt.iso(quando)},
          where: 'id_conta = ?',
          whereArgs: [idConta]);
      final caixa = await txn.query('caixa_sessao',
          columns: ['id_caixa'], where: "id_usuario = ? AND status = 'aberto'", whereArgs: [sessao.idUsuario], limit: 1);
      final receber = c.tipo == 'receber';
      final destinoSaida = destinosSaida.containsKey(c.destino) ? c.destino : 'desp_loja';
      final formaOk = (receber ? formasPagamentoVenda : formasPagamentoSaida).containsKey(formaPagamento)
          ? formaPagamento
          : 'dinheiro';
      final desc = '${receber ? 'Recebimento' : 'Pagamento'}: ${c.descricao}';
      await txn.insert('movimento_caixa', {
        'tipo': receber ? 'entrada' : 'saida',
        'valor': valor,
        'descricao': desc.length > 120 ? desc.substring(0, 120) : desc,
        'forma_pagamento': formaOk,
        'destino': receber ? 'recebimento' : destinoSaida,
        'data_hora': quando.toIso8601String(),
        'id_conta': idConta,
        'id_venda': c.origem == 'venda' ? r.first['id_origem'] : null,
        'id_fornecedor': c.idFornecedor,
        'id_caixa': caixa.isEmpty ? null : caixa.first['id_caixa'],
        'id_usuario': sessao.idUsuario,
      });
      if (quitada && c.origem == 'venda') {
        await txn.update('venda', {'status_pagamento': 'finalizado'},
            where: 'id_venda = ?', whereArgs: [r.first['id_origem']]);
      }
    });
  }

  Future<void> cancelar(int idConta) async {
    sessao.exigir('contas');
    final r = await db.query('conta', where: 'id_conta = ?', whereArgs: [idConta], limit: 1);
    if (r.isEmpty) return;
    if (r.first['origem'] == 'venda' || r.first['origem'] == 'entrada') {
      throw RegraException('Esta conta veio de uma venda ou compra: cancele pelo documento de origem.');
    }
    if ((r.first['valor_pago'] as num) > 0) throw RegraException('Conta com pagamento registrado não pode ser cancelada.');
    await db.update('conta', {'status': 'cancelada'}, where: 'id_conta = ?', whereArgs: [idConta]);
  }

  Future<Map<String, int>> resumo() async {
    final hoje = Fmt.iso(agora());
    final em3 = Fmt.iso(agora().add(const Duration(days: 3)));
    final r = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN tipo='receber' THEN valor - valor_pago END), 0) AS receber,
        COALESCE(SUM(CASE WHEN tipo='pagar' THEN valor - valor_pago END), 0) AS pagar,
        COALESCE(SUM(CASE WHEN tipo='receber' AND vencimento < ? THEN valor - valor_pago END), 0) AS receber_vencido,
        COALESCE(SUM(CASE WHEN tipo='pagar' AND vencimento < ? THEN valor - valor_pago END), 0) AS pagar_vencido,
        COALESCE(SUM(CASE WHEN tipo='receber' AND vencimento = ? THEN valor - valor_pago END), 0) AS receber_hoje,
        COALESCE(SUM(CASE WHEN tipo='pagar' AND vencimento = ? THEN valor - valor_pago END), 0) AS pagar_hoje,
        COALESCE(SUM(CASE WHEN vencimento >= ? AND vencimento <= ? THEN 1 ELSE 0 END), 0) AS proximas3
      FROM conta WHERE status = 'aberta'
    ''', [hoje, hoje, hoje, hoje, hoje, em3]);
    return r.first.map((k, v) => MapEntry(k, (v as num).toInt()));
  }

  /// Totais por dia de vencimento do mês (calendário).
  Future<Map<String, Map<String, int>>> calendario(int ano, int mes) async {
    final p = Periodo.mes(ano, mes);
    final r = await db.rawQuery('''
      SELECT vencimento, tipo, SUM(valor - valor_pago) AS v FROM conta
      WHERE status = 'aberta' AND vencimento >= ? AND vencimento < ? GROUP BY vencimento, tipo
    ''', [Fmt.iso(p.inicio), Fmt.iso(p.fim)]);
    final out = <String, Map<String, int>>{};
    for (final m in r) {
      out.putIfAbsent(m['vencimento'] as String, () => {})[m['tipo'] as String] = (m['v'] as num).toInt();
    }
    return out;
  }
}
