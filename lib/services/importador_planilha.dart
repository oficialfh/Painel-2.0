import 'package:excel/excel.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/formatters.dart';

/// Importação do histórico da planilha FLUXO DE CAIXA do aviário, com as
/// 6 regras de limpeza confirmadas em 06/12/2026:
/// 1. variações do mesmo produto viram um único produto;
/// 2. a quantidade escrita na descrição ("4 PAÇOCAS") é separada;
/// 3. linhas sem TIPO ficam "não informado" para classificar depois;
/// 4. datas montadas a partir de DATA (dia) + MES + ANO, com correções;
/// 5. cada forma de pagamento registrada separadamente (misto);
/// 6. balanço com a aba principal + aba de fornecedores (cópias ignoradas).
///
/// O núcleo trabalha com listas de valores simples (String, num, DateTime),
/// para poder ser testado sem arquivos reais (os dados dos clientes nunca
/// vão para o repositório).

// ------------------------------------------------------------ normalização
const Map<String, String> _acentos = {
  'Á': 'A', 'À': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E',
  'Í': 'I', 'Ì': 'I', 'Î': 'I', 'Ï': 'I', 'Ó': 'O', 'Ò': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
  'Ú': 'U', 'Ù': 'U', 'Û': 'U', 'Ü': 'U', 'Ç': 'C', 'Ñ': 'N',
};

String semAcento(String s) {
  final b = StringBuffer();
  for (final ch in s.toUpperCase().split('')) {
    b.write(_acentos[ch] ?? ch);
  }
  return b.toString();
}

String texto(Object? v) => v == null ? '' : v.toString().trim();

String normalizar(Object? v) => semAcento(texto(v)).replaceAll(RegExp(r'\s+'), ' ').trim();

const _palavrasVazias = {'DE', 'DA', 'DO', 'DAS', 'DOS', 'E', 'COM', 'C', 'P', 'PARA'};

/// Chave do produto para agrupar variações (regra 1).
String chaveProduto(String nome) {
  var s = normalizar(nome).replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}');
  s = s.replaceAll(RegExp(r'\b(LITROS?|LTS?)\b'), 'L');
  s = s.replaceAll(RegExp(r'[^A-Z0-9. ]'), ' ');
  final tokens = s
      .split(' ')
      .where((t) => t.isNotEmpty && !_palavrasVazias.contains(t))
      .map((t) => (t.length > 3 && t.endsWith('S') && !RegExp(r'\d').hasMatch(t)) ? t.substring(0, t.length - 1) : t)
      .map((t) => t.replaceAll(RegExp(r'\.0+$'), '').replaceAllMapped(RegExp(r'(\.\d*?)0+$'), (m) => m[1]!))
      .toList();
  return tokens.join();
}

/// Separa quantidade da descrição (regra 2): "4 PAÇOCAS" → (4, "PAÇOCAS").
(double?, String) separarQuantidade(String descricao) {
  final m = RegExp(r'^\s*\(?(\d{1,3}(?:[.,]\d{1,3})?)\)?\s*(?:X|UN|UND|UNID|UNIDADES?|PCT|PACOTES?)?\s+(\D.*)$',
          caseSensitive: false)
      .firstMatch(descricao);
  if (m == null) return (null, descricao.trim());
  final q = double.tryParse(m[1]!.replaceAll(',', '.'));
  if (q == null || q <= 0) return (null, descricao.trim());
  return (q, m[2]!.trim());
}

const Map<String, int> _meses = {
  'JANEIRO': 1, 'FEVEREIRO': 2, 'MARCO': 3, 'ABRIL': 4, 'MAIO': 5, 'JUNHO': 6, 'JULHO': 7,
  'AGOSTO': 8, 'SETEMBRO': 9, 'OUTUBRO': 10, 'NOVEMBRO': 11, 'NOVENBRO': 11, 'DEZEMBRO': 12,
  'JAN': 1, 'FEV': 2, 'MAR': 3, 'ABR': 4, 'MAI': 5, 'JUN': 6, 'JUL': 7, 'AGO': 8, 'SET': 9, 'OUT': 10, 'NOV': 11, 'DEZ': 12,
};

/// Mês por nome (aceita erros comuns como "NOVENBRO" e "MARCO") — regra 4.
int? mesDeTexto(Object? v) {
  if (v is num) return (v >= 1 && v <= 12) ? v.toInt() : null;
  final s = normalizar(v);
  if (s.isEmpty) return null;
  final n = int.tryParse(s);
  if (n != null) return (n >= 1 && n <= 12) ? n : null;
  if (_meses.containsKey(s)) return _meses[s];
  for (final e in _meses.entries) {
    if (e.key.length >= 4 && (s.startsWith(e.key.substring(0, 4)))) return e.value;
  }
  return null;
}

String formaVendaDe(Object? tipo) {
  final s = normalizar(tipo);
  if (s.contains('GRANEL') || s == 'KG') return 'granel';
  if (s.contains('FARDO')) return 'fardo';
  if (s.contains('DIVERS')) return 'diversos';
  if (s.contains('UND') || s.contains('PCT') || s.contains('UNIDADE') || s.contains('PACOTE')) return 'und_pct';
  return '';
}

String _formaUnica(String s) {
  if (s.contains('PARCEL') && s.contains('BOLETO')) return 'boleto_parcelado';
  if (s.contains('PARCEL')) return 'credito_parcelado';
  if (s.contains('AG') && s.contains('PAG')) return 'ag_pagamento';
  if (s.contains('PIX')) return 'pix';
  if (s.contains('DEB') || s.contains('DÉB')) return 'debito';
  if (s.contains('CRED')) return 'credito';
  if (s.contains('DINHEIRO')) return 'dinheiro';
  if (s.contains('BOLETO')) return 'boleto';
  if (s.contains('CHEQUE')) return 'cheque';
  if (s.contains('ESTOQUE')) return 'caixa_estoque';
  return '';
}

/// Formas de pagamento (regra 5). "DINHEIRO E DÉBITO" → [dinheiro, debito].
List<String> formasDePagamento(Object? v) {
  final s = normalizar(v);
  if (s.isEmpty) return const [];
  if (s.contains('ESTOQUE')) return const ['caixa_estoque'];
  final partes = s.split(RegExp(r'\s+E\s+|/|\+|;')).map((p) => p.trim()).where((p) => p.isNotEmpty);
  final out = <String>[];
  for (final p in partes) {
    final f = _formaUnica(p);
    if (f.isNotEmpty && !out.contains(f)) out.add(f);
  }
  return out;
}

String statusDe(Object? v, String forma) {
  final s = normalizar(v);
  if (s.contains('AGUARD')) return 'aguardando';
  if (s.contains('DEBITO') || s.contains('DÉBITO')) return 'em_debito';
  if (s.contains('FINALIZ')) return 'finalizado';
  return forma == 'ag_pagamento' ? 'aguardando' : 'finalizado';
}

String destinoDe(Object? v) {
  final s = normalizar(v);
  if (s.contains('LABORE')) return 'pro_labore';
  if (s.contains('FORNEC')) return 'fornecedor';
  if (s.contains('LOJA')) return 'desp_loja';
  if (s.contains('MANUT')) return 'manutencao';
  if (s.contains('ESTOQUE')) return 'caixa_estoque';
  if (s.contains('RH') || s.contains('DP')) return 'dp_rh';
  if (s.contains('MEI') || s.contains('IMPOST') || s.contains('TRIBUT')) return 'mei_impostos';
  if (s.contains('INVEST')) return 'investimentos';
  return 'desp_loja';
}

int? centavos(Object? v) {
  if (v == null) return null;
  if (v is num) return (v * 100).round();
  final s = texto(v);
  if (s.isEmpty || s.toUpperCase().contains('XX')) return null;
  return Fmt.centavosDeTexto(s);
}

double? numero(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return Fmt.numeroDeTexto(texto(v));
}

/// Hora "14:00", "8:00" ou DateTime → (hora, minuto).
(int, int)? horaDe(Object? v) {
  if (v is DateTime) return (v.hour, v.minute);
  if (v is num && v > 0 && v < 1) {
    final min = (v * 24 * 60).round();
    return (min ~/ 60, min % 60);
  }
  final m = RegExp(r'^(\d{1,2})[:h](\d{2})').firstMatch(texto(v));
  if (m == null) return null;
  final h = int.parse(m[1]!), mi = int.parse(m[2]!);
  if (h > 23 || mi > 59) return null;
  return (h, mi);
}

bool telefoneValido(String t) => RegExp(r'\d').allMatches(t).length >= 8 && !normalizar(t).contains('TELEFONE');

// ------------------------------------------------------------ plano
class ItemPlano {
  final String chaveProduto;
  final String nomeOriginal;
  final double quantidade;
  final String formaVenda; // '' = não informado
  const ItemPlano(this.chaveProduto, this.nomeOriginal, this.quantidade, this.formaVenda);
}

class VendaPlano {
  final int linha;
  final DateTime data;
  final bool semHora;
  final String? cliente;
  final String? telefone;
  final ItemPlano item;
  final int valor;
  final List<String> formas; // 1 forma ou várias (misto)
  final String status;
  final String? observacao;
  const VendaPlano(this.linha, this.data, this.semHora, this.cliente, this.telefone, this.item, this.valor,
      this.formas, this.status, this.observacao);
}

class SaidaPlano {
  final int linha;
  final DateTime data;
  final int valor;
  final String destino;
  final String forma;
  final String descricao;
  final String? fornecedor;
  const SaidaPlano(this.linha, this.data, this.valor, this.destino, this.forma, this.descricao, this.fornecedor);
}

class ProdutoPlano {
  final String chave;
  final Map<String, int> nomes = {};
  final Map<String, int> formas = {};
  int somaPreco = 0;
  double somaQtd = 0;
  int vendas = 0;
  ProdutoPlano(this.chave);

  String get nome {
    final e = nomes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return _titulo(e.first.key);
  }

  String get formaVenda {
    final e = formas.entries.where((x) => x.key.isNotEmpty).toList()..sort((a, b) => b.value.compareTo(a.value));
    return e.isEmpty ? '' : e.first.key;
  }

  int get precoSugerido => somaQtd <= 0 ? 0 : (somaPreco / somaQtd).round();
}

String _titulo(String s) {
  final t = s.trim().toLowerCase().split(RegExp(r'\s+')).map((w) {
    if (w.isEmpty) return w;
    if (const {'de', 'da', 'do', 'e', 'com'}.contains(w)) return w;
    return w[0].toUpperCase() + w.substring(1);
  }).join(' ');
  return t.length > 80 ? t.substring(0, 80) : t;
}

class Aviso {
  final String aba;
  final int linha;
  final String mensagem;
  const Aviso(this.aba, this.linha, this.mensagem);
  @override
  String toString() => '$aba, linha $linha: $mensagem';
}

class PlanoImportacao {
  final List<VendaPlano> vendas = [];
  final List<SaidaPlano> saidas = [];
  final Map<String, ProdutoPlano> produtos = {};
  final Map<String, ({String nome, String? telefone})> clientes = {};
  final Set<String> fornecedores = {};
  final List<Aviso> avisos = [];
  int linhasLidas = 0;
  int linhasIgnoradas = 0;
  int datasDeduzidas = 0;
  int quantidadesSeparadas = 0;
  int semTipo = 0;
  int pagamentosMistos = 0;

  int get faturamento => vendas.fold(0, (s, v) => s + v.valor);
  int get totalSaidas => saidas.fold(0, (s, v) => s + v.valor);
  DateTime? get inicio => vendas.isEmpty ? null : vendas.map((v) => v.data).reduce((a, b) => a.isBefore(b) ? a : b);
  DateTime? get fim => vendas.isEmpty ? null : vendas.map((v) => v.data).reduce((a, b) => a.isAfter(b) ? a : b);
}

// ------------------------------------------------------------ leitura
/// Lê as linhas da aba principal (com cabeçalho na primeira linha).
void lerFluxoDeCaixa(List<List<Object?>> linhas, PlanoImportacao plano, {String aba = 'FLUXO DE CAIXA OFICIAL', DateTime? hoje}) {
  if (linhas.isEmpty) return;
  final cab = linhas.first.map(normalizar).toList();
  int col(String nome, {int ocorrencia = 1}) {
    var n = 0;
    for (var i = 0; i < cab.length; i++) {
      if (cab[i] == nome || cab[i].startsWith(nome)) {
        n++;
        if (n == ocorrencia) return i;
      }
    }
    return -1;
  }

  final cData = col('DATA'), cHora = col('HORA'), cCliente = col('NOME DO CLIENTE'), cTel = col('TELEFONE');
  final cProd = col('DESCRICAO DOS PRODUTOS'), cTipo = col('TIPO'), cKg = col('KG'), cQtd = col('QTD');
  final cEnt = col('ENTRADA'), cPag = col('PAGAMENTO'), cStatus = col('STATUS'), cSai = col('SAIDA');
  final cDest = col('DESTINO'), cFormaSai = col('FORMA DE PGT'), cMes = col('MES'), cAno = col('ANO');
  final cObs = col('OBSERVACOES');
  // A segunda coluna "DESCRIÇÃO" (sem "DOS PRODUTOS") é a descrição da saída.
  var cDescSai = -1;
  for (var i = 0; i < cab.length; i++) {
    if (cab[i] == 'DESCRICAO') cDescSai = i;
  }
  if (cEnt < 0 || cProd < 0) {
    plano.avisos.add(Aviso(aba, 1, 'Colunas ENTRADA R\$ ou DESCRIÇÃO DOS PRODUTOS não encontradas.'));
    return;
  }
  Object? v(List<Object?> r, int c) => (c >= 0 && c < r.length) ? r[c] : null;

  int? ultimoMes, ultimoAno, ultimoDia;
  final limite = (hoje ?? DateTime.now()).add(const Duration(days: 1));
  for (var li = 1; li < linhas.length; li++) {
    final r = linhas[li];
    final linha = li + 1;
    if (r.every((c) => texto(c).isEmpty)) continue;
    plano.linhasLidas++;
    final entrada = centavos(v(r, cEnt));
    final saida = centavos(v(r, cSai));
    if ((entrada == null || entrada <= 0) && (saida == null || saida == 0)) {
      plano.linhasIgnoradas++;
      continue;
    }

    // --- data (regra 4)
    int? dia, mes, ano;
    final d0 = v(r, cData);
    if (d0 is DateTime) {
      dia = d0.day;
      mes = d0.month;
      ano = d0.year;
    } else {
      final dn = numero(d0);
      dia = (dn != null && dn >= 1 && dn <= 31) ? dn.toInt() : null;
    }
    mes ??= mesDeTexto(v(r, cMes));
    final anoN = numero(v(r, cAno));
    ano ??= (anoN != null && anoN >= 2000 && anoN <= 2100) ? anoN.toInt() : null;
    var deduzida = false;
    if (mes == null && ultimoMes != null) {
      mes = ultimoMes;
      deduzida = true;
    }
    if (ano == null && ultimoAno != null) {
      ano = ultimoAno;
      deduzida = true;
    }
    if (dia == null && ultimoDia != null) {
      dia = ultimoDia;
      deduzida = true;
    }
    if (dia == null || mes == null || ano == null) {
      plano.linhasIgnoradas++;
      plano.avisos.add(Aviso(aba, linha, 'Data incompleta e sem linha anterior para deduzir: ignorada.'));
      continue;
    }
    if (deduzida) {
      plano.datasDeduzidas++;
      plano.avisos.add(Aviso(aba, linha, 'Data deduzida pela linha anterior ($dia/$mes/$ano): confira.'));
    }
    ultimoDia = dia;
    ultimoMes = mes;
    ultimoAno = ano;
    final h = horaDe(v(r, cHora));
    var data = DateTime(ano, mes, dia, h?.$1 ?? 12, h?.$2 ?? 0);
    if (data.month != mes) {
      plano.avisos.add(Aviso(aba, linha, 'Dia $dia não existe em $mes/$ano: usado o último dia do mês.'));
      data = DateTime(ano, mes + 1, 0, h?.$1 ?? 12, h?.$2 ?? 0);
    }
    if (data.isAfter(limite)) {
      plano.avisos.add(Aviso(aba, linha, 'Data no futuro (${Fmt.data(data)}): confira.'));
    }

    final descricao = texto(v(r, cProd));

    // --- venda
    if (entrada != null && entrada > 0) {
      if (descricao.isEmpty) {
        plano.avisos.add(Aviso(aba, linha, 'Venda sem descrição do produto: importada como "Mercadorias diversas".'));
      }
      var (qDesc, nome) = separarQuantidade(descricao.isEmpty ? 'Mercadorias diversas' : descricao);
      var forma = formaVendaDe(v(r, cTipo));
      final kg = numero(v(r, cKg));
      final qtdCol = numero(v(r, cQtd));
      double qtd;
      if (forma == 'granel' && kg != null && kg > 0) {
        qtd = kg;
      } else if (qDesc != null) {
        qtd = qDesc;
        plano.quantidadesSeparadas++;
      } else if (qtdCol != null && qtdCol > 0) {
        qtd = qtdCol;
      } else if (kg != null && kg > 0 && kg < 100) {
        qtd = kg;
      } else {
        qtd = 1;
      }
      if (forma.isEmpty) plano.semTipo++;
      final chave = chaveProduto(nome);
      final pp = plano.produtos.putIfAbsent(chave.isEmpty ? 'DIVERSOS' : chave, () => ProdutoPlano(chave.isEmpty ? 'DIVERSOS' : chave));
      pp.nomes[nome] = (pp.nomes[nome] ?? 0) + 1;
      pp.formas[forma] = (pp.formas[forma] ?? 0) + 1;
      pp.somaPreco += entrada;
      pp.somaQtd += qtd;
      pp.vendas++;

      var formas = formasDePagamento(v(r, cPag));
      if (formas.isEmpty) formas = ['nao_informado'];
      if (formas.length > 1) {
        plano.pagamentosMistos++;
        plano.avisos.add(Aviso(aba, linha, 'Pagamento combinado (${texto(v(r, cPag))}): valor dividido igualmente entre as formas; confira.'));
      }
      final status = statusDe(v(r, cStatus), formas.first);
      final nomeCli = texto(v(r, cCliente));
      final tel = texto(v(r, cTel));
      String? chaveCli;
      if (nomeCli.isNotEmpty) {
        chaveCli = normalizar(nomeCli).replaceAll(RegExp(r'\s*-\s*'), ' - ');
        final atual = plano.clientes[chaveCli];
        plano.clientes[chaveCli] = (
          nome: atual?.nome ?? _titulo(nomeCli),
          telefone: atual?.telefone ?? (telefoneValido(tel) ? tel : null),
        );
      }
      final obs = texto(v(r, cObs));
      plano.vendas.add(VendaPlano(linha, data, h == null, chaveCli, telefoneValido(tel) ? tel : null,
          ItemPlano(pp.chave, nome, qtd, forma), entrada, formas, status,
          (obs.isEmpty || normalizar(obs) == 'S/A') ? null : obs));
    }

    // --- saída
    if (saida != null && saida != 0) {
      final destino = destinoDe(v(r, cDest));
      final formas = formasDePagamento(v(r, cFormaSai));
      var desc = texto(v(r, cDescSai));
      if (desc.isEmpty) desc = descricao.isEmpty ? (destino == 'pro_labore' ? 'Pró-labore' : 'Saída') : descricao;
      if (destino == 'pro_labore' && descricao.isNotEmpty && !desc.contains(descricao)) desc = '$desc — $descricao';
      plano.saidas.add(SaidaPlano(linha, data, saida.abs(), destino,
          formas.isEmpty ? 'nao_informado' : formas.first, desc.length > 120 ? desc.substring(0, 120) : desc, null));
    }
  }
}

/// Lê a aba FORNECEDOR(TRATANDO): compras e salários pagos (regra 6).
void lerFornecedores(List<List<Object?>> linhas, PlanoImportacao plano, {String aba = 'FORNECEDOR(TRATANDO)'}) {
  for (var li = 1; li < linhas.length; li++) {
    final r = linhas[li];
    if (r.every((c) => texto(c).isEmpty)) continue;
    final data = r.isNotEmpty && r[0] is DateTime ? r[0] as DateTime : null;
    if (data == null) {
      plano.avisos.add(Aviso(aba, li + 1, 'Linha sem data: ignorada.'));
      continue;
    }
    String? fornecedor;
    for (final c in r) {
      final m = RegExp(r'Fornecedor:\s*(.+)', caseSensitive: false).firstMatch(texto(c));
      if (m != null) fornecedor = m[1]!.trim();
    }
    final desc = r.length > 1 ? texto(r[1]) : '';
    final salario = RegExp(r'sal[aá]rio', caseSensitive: false).hasMatch(r.map(texto).join(' '));
    final saida = r.length > 5 ? centavos(r[5]) : null;
    if (saida == null || saida == 0) continue;
    final formas = r.length > 6 ? formasDePagamento(r[6]) : const <String>[];
    final nomeF = fornecedor == null ? null : _titulo(fornecedor);
    if (nomeF != null && !salario) plano.fornecedores.add(nomeF);
    final d = salario ? 'Salário${nomeF != null ? ' — $nomeF' : ''}' : 'Compra — ${desc.isEmpty ? 'mercadoria' : desc}';
    plano.saidas.add(SaidaPlano(li + 1, DateTime(data.year, data.month, data.day, 12), saida.abs(),
        salario ? 'dp_rh' : 'fornecedor', formas.isEmpty ? 'nao_informado' : formas.first,
        d.length > 120 ? d.substring(0, 120) : d, salario ? null : nomeF));
  }
}

/// Junta chaves de produto em que uma é prefixo de outra (≥ 10 letras),
/// ex.: "SPECIALDOGTRADICION" e "SPECIALDOGTRADICIONAL" (regra 1).
void unificarProdutos(PlanoImportacao plano) {
  final chaves = plano.produtos.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  final destino = <String, String>{};
  for (final curta in chaves.reversed) {
    if (curta.length < 10) continue;
    for (final longa in chaves) {
      if (longa.length <= curta.length) break;
      if (longa.startsWith(curta) && !destino.containsKey(longa)) {
        destino[curta] = longa;
        break;
      }
    }
  }
  for (final e in destino.entries) {
    final de = plano.produtos.remove(e.key);
    var alvo = e.value;
    while (destino.containsKey(alvo)) {
      alvo = destino[alvo]!;
    }
    final para = plano.produtos[alvo];
    if (de == null || para == null) continue;
    de.nomes.forEach((k, v) => para.nomes[k] = (para.nomes[k] ?? 0) + v);
    de.formas.forEach((k, v) => para.formas[k] = (para.formas[k] ?? 0) + v);
    para.somaPreco += de.somaPreco;
    para.somaQtd += de.somaQtd;
    para.vendas += de.vendas;
    for (var i = 0; i < plano.vendas.length; i++) {
      final v = plano.vendas[i];
      if (v.item.chaveProduto == e.key) {
        plano.vendas[i] = VendaPlano(v.linha, v.data, v.semHora, v.cliente, v.telefone,
            ItemPlano(alvo, v.item.nomeOriginal, v.item.quantidade, v.item.formaVenda), v.valor, v.formas, v.status, v.observacao);
      }
    }
  }
}

/// Lê o arquivo .xlsx e monta o plano (abas de cópia/backup são ignoradas).
PlanoImportacao planejarDeXlsx(List<int> bytes, {DateTime? hoje}) {
  final excel = Excel.decodeBytes(bytes);
  final plano = PlanoImportacao();
  String? principal, fornec;
  for (final nome in excel.tables.keys) {
    final n = normalizar(nome);
    if (n.contains('BACKUP') || n.contains('COPIA')) continue;
    if (n.contains('FLUXO DE CAIXA') && principal == null) principal = nome;
    if (n.contains('FORNECEDOR') && fornec == null) fornec = nome;
  }
  principal ??= excel.tables.keys.first;
  lerFluxoDeCaixa(_linhas(excel.tables[principal]!), plano, aba: principal, hoje: hoje);
  if (fornec != null) lerFornecedores(_linhas(excel.tables[fornec]!), plano, aba: fornec);
  unificarProdutos(plano);
  return plano;
}

List<List<Object?>> _linhas(Sheet s) => s.rows.map((r) => r.map((c) => _valor(c?.value)).toList()).toList();

Object? _valor(CellValue? v) {
  if (v == null) return null;
  if (v is IntCellValue) return v.value;
  if (v is DoubleCellValue) return v.value;
  if (v is DateCellValue) return DateTime(v.year, v.month, v.day);
  if (v is DateTimeCellValue) return DateTime(v.year, v.month, v.day, v.hour, v.minute);
  if (v is TimeCellValue) return '${v.hour}:${v.minute.toString().padLeft(2, '0')}';
  if (v is BoolCellValue) return v.value;
  return v.toString();
}

// ------------------------------------------------------------ gravação
class ResultadoImportacao {
  final int vendas;
  final int saidas;
  final int produtosCriados;
  final int clientesCriados;
  final int fornecedoresCriados;
  final int contasAbertas;
  final int faturamento;
  final int totalSaidas;
  final List<Aviso> avisos;
  const ResultadoImportacao(this.vendas, this.saidas, this.produtosCriados, this.clientesCriados,
      this.fornecedoresCriados, this.contasAbertas, this.faturamento, this.totalSaidas, this.avisos);
}

/// Remove uma importação anterior (para reimportar sem duplicar).
Future<void> limparImportacao(Database db) async {
  await db.transaction((txn) async {
    await txn.execute("DELETE FROM movimento_caixa WHERE origem = 'importacao'");
    await txn.execute(
        "DELETE FROM conta WHERE origem = 'venda' AND id_origem IN (SELECT id_venda FROM venda WHERE origem = 'importacao')");
    await txn.execute(
        "DELETE FROM venda_pagamento WHERE id_venda IN (SELECT id_venda FROM venda WHERE origem = 'importacao')");
    await txn.execute("DELETE FROM item_venda WHERE id_venda IN (SELECT id_venda FROM venda WHERE origem = 'importacao')");
    await txn.execute("DELETE FROM venda WHERE origem = 'importacao'");
  });
}

Future<bool> existeImportacao(Database db) async =>
    (await db.rawQuery("SELECT 1 FROM venda WHERE origem = 'importacao' LIMIT 1")).isNotEmpty;

/// Grava o plano no banco, em uma única transação.
Future<ResultadoImportacao> gravarPlano(Database db, PlanoImportacao plano, {int? idUsuario, DateTime? agora}) async {
  final momento = (agora ?? DateTime.now()).toIso8601String();
  var prodCriados = 0, cliCriados = 0, fornCriados = 0, contas = 0;
  await db.transaction((txn) async {
    // Produtos: reaproveita pelo sinônimo ou pelo nome; senão cria (cadastro incompleto).
    final idProduto = <String, int>{};
    for (final pp in plano.produtos.values) {
      final sin = await txn.query('produto_sinonimo', where: 'texto = ?', whereArgs: [pp.chave], limit: 1);
      if (sin.isNotEmpty) {
        idProduto[pp.chave] = sin.first['id_produto'] as int;
        continue;
      }
      final forma = pp.formaVenda.isEmpty ? 'und_pct' : pp.formaVenda;
      final existente = await txn.query('produto',
          columns: ['id_produto'], where: 'lower(nome) = lower(?) AND forma_venda = ? AND ativo = 1',
          whereArgs: [pp.nome, forma], limit: 1);
      int id;
      if (existente.isNotEmpty) {
        id = existente.first['id_produto'] as int;
      } else {
        id = await txn.insert('produto', {
          'nome': pp.nome,
          'categoria': _categoriaDe(pp.chave),
          'subcategoria': _subcategoriaDe(pp.chave),
          'especie': _especieDe(pp.chave),
          'forma_venda': forma,
          'preco_custo': 0,
          'preco_venda': pp.precoSugerido,
          'cadastro_incompleto': 1,
          'criado_em': momento,
        });
        prodCriados++;
      }
      idProduto[pp.chave] = id;
      await txn.insert('produto_sinonimo', {'texto': pp.chave, 'id_produto': id},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    // Clientes (agrupados pelo nome normalizado).
    final idCliente = <String, int>{};
    for (final e in plano.clientes.entries) {
      final ex = await txn.query('cliente',
          columns: ['id_cliente'], where: 'upper(nome) = upper(?) AND ativo = 1', whereArgs: [e.value.nome], limit: 1);
      if (ex.isNotEmpty) {
        idCliente[e.key] = ex.first['id_cliente'] as int;
      } else {
        final tel = e.value.telefone;
        idCliente[e.key] = await txn.insert('cliente', {
          'nome': e.value.nome.length > 80 ? e.value.nome.substring(0, 80) : e.value.nome,
          'telefone': (tel != null && tel.length >= 8 && tel.length <= 20) ? tel : null,
          'criado_em': momento,
        });
        cliCriados++;
      }
    }
    // Fornecedores.
    final idFornecedor = <String, int>{};
    for (final nome in plano.fornecedores) {
      final ex = await txn.query('fornecedor',
          columns: ['id_fornecedor'], where: 'lower(nome) = lower(?) AND ativo = 1', whereArgs: [nome], limit: 1);
      if (ex.isNotEmpty) {
        idFornecedor[nome] = ex.first['id_fornecedor'] as int;
      } else {
        idFornecedor[nome] = await txn.insert('fornecedor', {'nome': nome, 'criado_em': momento});
        fornCriados++;
      }
    }
    // Vendas.
    for (final v in plano.vendas) {
      final misto = v.formas.length > 1;
      final forma = misto ? 'misto' : v.formas.first;
      final formaOk = const ['dinheiro', 'pix', 'debito', 'credito', 'credito_parcelado', 'ag_pagamento', 'misto', 'nao_informado']
              .contains(forma)
          ? forma
          : 'nao_informado';
      final idVenda = await txn.insert('venda', {
        'data_hora': v.data.toIso8601String(),
        'sem_hora': v.semHora ? 1 : 0,
        'forma_pagamento': formaOk,
        'status_pagamento': v.status,
        'valor_bruto': v.valor,
        'valor_total': v.valor,
        'lucro_total': 0,
        'id_cliente': v.cliente == null ? null : idCliente[v.cliente],
        'id_usuario': idUsuario,
        'origem': 'importacao',
        'observacao': v.observacao,
      });
      final qtd = v.item.quantidade <= 0 ? 1.0 : v.item.quantidade;
      await txn.insert('item_venda', {
        'id_venda': idVenda,
        'id_produto': idProduto[v.item.chaveProduto],
        'descricao': v.item.nomeOriginal.length > 120 ? v.item.nomeOriginal.substring(0, 120) : v.item.nomeOriginal,
        'forma_venda': v.item.formaVenda.isEmpty ? 'nao_informado' : v.item.formaVenda,
        'quantidade': qtd,
        'preco_unitario': (v.valor / qtd).round(),
        'subtotal': v.valor,
      });
      final partes = <(String, int)>[];
      if (misto) {
        final base = v.valor ~/ v.formas.length;
        for (var i = 0; i < v.formas.length; i++) {
          final f = const ['dinheiro', 'pix', 'debito', 'credito'].contains(v.formas[i]) ? v.formas[i] : 'dinheiro';
          final valor = i == v.formas.length - 1 ? v.valor - base * (v.formas.length - 1) : base;
          if (valor > 0) {
            partes.add((f, valor));
            await txn.insert('venda_pagamento', {'id_venda': idVenda, 'forma': f, 'valor': valor});
          }
        }
      } else {
        partes.add((formaOk, v.valor));
      }
      if (v.status == 'finalizado') {
        for (final (f, valor) in partes) {
          await txn.insert('movimento_caixa', {
            'tipo': 'entrada',
            'valor': valor,
            'descricao': 'Venda #$idVenda (planilha)',
            'forma_pagamento': f,
            'destino': 'venda',
            'data_hora': v.data.toIso8601String(),
            'id_venda': idVenda,
            'id_usuario': idUsuario,
            'origem': 'importacao',
          });
        }
      } else {
        await txn.insert('conta', {
          'tipo': 'receber',
          'descricao': '${v.status == 'em_debito' ? 'Fiado' : 'Aguardando pagamento'} — venda #$idVenda (planilha)',
          'id_cliente': v.cliente == null ? null : idCliente[v.cliente],
          'destino': 'venda',
          'valor': v.valor,
          'vencimento': Fmt.iso(v.data),
          'origem': 'venda',
          'id_origem': idVenda,
          'criado_em': momento,
        });
        contas++;
      }
    }
    // Saídas.
    for (final s in plano.saidas) {
      await txn.insert('movimento_caixa', {
        'tipo': 'saida',
        'valor': s.valor,
        'descricao': s.descricao.isEmpty ? 'Saída' : s.descricao,
        'forma_pagamento': s.forma,
        'destino': s.destino,
        'data_hora': s.data.toIso8601String(),
        'id_fornecedor': s.fornecedor == null ? null : idFornecedor[s.fornecedor],
        'id_usuario': idUsuario,
        'origem': 'importacao',
      });
    }
    await txn.insert('auditoria', {
      'id_usuario': idUsuario,
      'acao': 'importacao',
      'detalhe': 'Importou ${plano.vendas.length} vendas e ${plano.saidas.length} saídas da planilha',
      'data_hora': momento,
    });
  });
  return ResultadoImportacao(plano.vendas.length, plano.saidas.length, prodCriados, cliCriados, fornCriados, contas,
      plano.faturamento, plano.totalSaidas, plano.avisos);
}

String _categoriaDe(String chave) {
  if (RegExp(r'RACAO|DOG|CAT|GOLDEN|PREMIER|UNNA|FORMULA|BILLY|BOLLY|GATO|CAO|CAES|FILHOTE|ADULTO|SACHE').hasMatch(chave)) return 'racao';
  if (RegExp(r'MISTURA|ALPISTE|PAINCO|SEMENTE|GIRASSOL|NIGER|CALOPSITA|PERIQUITO|CANARIO|CALCIO|FARINHADA').hasMatch(chave)) return 'semente';
  if (RegExp(r'GAIOLA|VIVEIRO').hasMatch(chave)) return 'gaiola';
  if (RegExp(r'VERMIFUGO|REMEDIO|ANTIPULGA|VITAMINA|ANTIBIOTICO|POMADA').hasMatch(chave)) return 'veterinario';
  if (RegExp(r'COMEDOURO|BEBEDOURO|COLEIRA|BRINQUEDO|POLEIRO|TAPETE|AREIA|SHAMPOO').hasMatch(chave)) return 'acessorio';
  return 'outros';
}

String? _subcategoriaDe(String chave) {
  if (RegExp(r'COCA|GUARANA|AGUA|REFRI|SUCO|CERVEJA|SUKITA|FANTA').hasMatch(chave)) return 'Bebidas';
  if (RegExp(r'PACOCA|DOCE|BALA|CHOCOLATE|PIRULITO|SALGADINHO').hasMatch(chave)) return 'Doces e snacks';
  if (RegExp(r'CARVAO').hasMatch(chave)) return 'Carvão';
  if (RegExp(r'AREIA|TAPETE|HIGIEN').hasMatch(chave)) return 'Areia, tapete e higiene';
  return null;
}

String? _especieDe(String chave) {
  if (RegExp(r'GATO|CAT\b|CATMIX|FELIN|CAT').hasMatch(chave)) return 'gatos';
  if (RegExp(r'DOG|CAO|CAES|CACHORRO|CANIN').hasMatch(chave)) return 'caes';
  if (RegExp(r'MISTURA|ALPISTE|PAINCO|CALOPSITA|PERIQUITO|CANARIO|PASSARO|AVE|NIGER|GIRASSOL').hasMatch(chave)) return 'passaros';
  return null;
}
