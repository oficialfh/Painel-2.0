import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositorios.dart';
import '../../services/importador_planilha.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../tema.dart';
import '../widgets.dart';

PlanoImportacao _planejar(Uint8List bytes) => planejarDeXlsx(bytes);

/// Configurações (só master): dados da empresa e logo do relatório,
/// taxas de cartão (em aberto para a loja informar), meta, regras e a
/// importação da planilha histórica.
class ConfiguracoesPage extends StatelessWidget {
  const ConfiguracoesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Abas(
      cabecalho: CabecalhoPagina('Configurações', subtitulo: 'Empresa, taxas, regras e importação de dados'),
      abas: [
        ('Empresa e regras', Icons.store, _Empresa()),
        ('Importar planilha', Icons.upload_file, _Importacao()),
      ],
    );
  }
}

class _Empresa extends StatelessWidget {
  const _Empresa();
  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<EmpresaConfig>(
      chave: loja.versao,
      carregar: loja.config.carregar,
      construir: (context, c) => _FormEmpresa(key: ValueKey(loja.versao), cfg: c),
    );
  }
}

class _FormEmpresa extends StatefulWidget {
  final EmpresaConfig cfg;
  const _FormEmpresa({super.key, required this.cfg});
  @override
  State<_FormEmpresa> createState() => _FormEmpresaState();
}

class _FormEmpresaState extends State<_FormEmpresa> {
  final _form = GlobalKey<FormState>();
  late final c = widget.cfg;
  late final _nome = TextEditingController(text: c.nome);
  late final _cnpj = TextEditingController(text: c.cnpj);
  late final _end = TextEditingController(text: c.endereco);
  late final _tel = TextEditingController(text: c.telefone);
  late final _meta = TextEditingController(text: c.metaMensal == 0 ? '' : (c.metaMensal / 100).toStringAsFixed(2).replaceAll('.', ','));
  late final _deb = TextEditingController(text: _pct(c.taxaDebito));
  late final _cred = TextEditingController(text: _pct(c.taxaCredito));
  late final _parc = TextEditingController(text: _pct(c.taxaParcelado));
  late final _prazo = TextEditingController(text: '${c.prazoCreditoDias}');
  late final _validade = TextEditingController(text: '${c.alertaValidadeDias}');
  late final _desc = TextEditingController(text: _pct(c.limiteDescontoVendedor));
  late Uint8List? _logo = c.logo;
  late String _retirada = c.retiradaPor;

  static String _pct(double v) => v == 0 ? '' : v.toString().replaceAll('.', ',');
  double _num(TextEditingController t) => Fmt.numeroDeTexto(t.text) ?? 0;
  String? _vazio(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    final loja = context.read<Loja>();
    await executar(
      context,
      () => loja.config.salvar(EmpresaConfig(
        nome: _nome.text.trim(),
        cnpj: _vazio(_cnpj.text),
        endereco: _vazio(_end.text),
        telefone: _vazio(_tel.text),
        logo: _logo,
        metaMensal: Fmt.centavosDeTexto(_meta.text) ?? 0,
        retiradaPor: _retirada,
        alertaValidadeDias: _num(_validade).round().clamp(1, 365),
        taxaDebito: _num(_deb),
        taxaCredito: _num(_cred),
        taxaParcelado: _num(_parc),
        prazoCreditoDias: _num(_prazo).round().clamp(0, 120),
        limiteDescontoVendedor: _num(_desc).clamp(0, 100).toDouble(),
      )),
      sucesso: 'Configurações salvas.',
    );
  }

  @override
  Widget build(BuildContext context) {
    String? pct(String? v) {
      if ((v ?? '').trim().isEmpty) return null;
      final n = Fmt.numeroDeTexto(v);
      return (n == null || n < 0 || n > 100) ? 'Informe de 0 a 100' : null;
    }

    return Form(
      key: _form,
      child: Rolavel(children: [
        Secao(
          titulo: 'Dados da empresa (aparecem no relatório PDF)',
          child: Column(children: [
            const Align(alignment: Alignment.centerLeft, child: Text('Logo do relatório (se vazio, usa a logo do app)')),
            const SizedBox(height: 6),
            EditorFoto(foto: _logo, icone: Icons.storefront, aoMudar: (f) => setState(() => _logo = f)),
            const SizedBox(height: 12),
            TextFormField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome da empresa'), validator: (v) => Validadores.texto(v, campo: 'o nome')),
            const SizedBox(height: 12),
            Grade(larguraMinima: 240, children: [
              TextFormField(controller: _cnpj, decoration: const InputDecoration(labelText: 'CNPJ (opcional)')),
              TextFormField(controller: _tel, decoration: const InputDecoration(labelText: 'Telefone (opcional)')),
            ]),
            const SizedBox(height: 12),
            TextFormField(controller: _end, decoration: const InputDecoration(labelText: 'Endereço (opcional)')),
          ]),
        ),
        Secao(
          titulo: 'Taxas das maquininhas de cartão',
          ajuda: 'Deixe em branco até saber as taxas. Usadas para estimar o valor líquido no Financeiro.',
          child: Grade(larguraMinima: 200, children: [
            TextFormField(controller: _deb, decoration: const InputDecoration(labelText: 'Débito', suffixText: '%'), validator: pct),
            TextFormField(controller: _cred, decoration: const InputDecoration(labelText: 'Crédito à vista', suffixText: '%'), validator: pct),
            TextFormField(controller: _parc, decoration: const InputDecoration(labelText: 'Crédito parcelado', suffixText: '%'), validator: pct),
            TextFormField(controller: _prazo, decoration: const InputDecoration(labelText: 'Prazo de recebimento do crédito', suffixText: 'dias')),
          ]),
        ),
        Secao(
          titulo: 'Metas e regras',
          child: Column(children: [
            Grade(larguraMinima: 220, children: [
              CampoMoeda(_meta, 'Meta de faturamento mensal', obrigatorio: false),
              TextFormField(controller: _validade, decoration: const InputDecoration(labelText: 'Avisar validade com antecedência de', suffixText: 'dias')),
              TextFormField(controller: _desc, decoration: const InputDecoration(labelText: 'Desconto máximo do vendedor', suffixText: '%'), validator: pct),
            ]),
            const SizedBox(height: 12),
            const Align(alignment: Alignment.centerLeft, child: Text('Retirada de mercadoria (pró-labore) é valorizada pelo:')),
            RadioGroup<String>(
              groupValue: _retirada,
              onChanged: (v) => setState(() => _retirada = v ?? _retirada),
              child: const Row(children: [
                Expanded(child: RadioListTile(value: 'custo', title: Text('Preço de custo'))),
                Expanded(child: RadioListTile(value: 'venda', title: Text('Preço de venda'))),
              ]),
            ),
          ]),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('Salvar configurações')),
        ),
      ]),
    );
  }
}

class _Importacao extends StatefulWidget {
  const _Importacao();
  @override
  State<_Importacao> createState() => _ImportacaoState();
}

class _ImportacaoState extends State<_Importacao> {
  PlanoImportacao? _plano;
  ResultadoImportacao? _resultado;
  String? _arquivo;
  bool _ocupado = false;

  Future<void> _escolher() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx'], withData: true);
    final f = r?.files.single;
    if (f == null || f.bytes == null) return;
    setState(() {
      _ocupado = true;
      _plano = null;
      _resultado = null;
      _arquivo = f.name;
    });
    try {
      final plano = await compute(_planejar, f.bytes!);
      if (mounted) setState(() => _plano = plano);
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Não foi possível ler a planilha: $e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _importar() async {
    final loja = context.read<Loja>();
    final plano = _plano!;
    final existe = await existeImportacao(loja.db);
    if (!mounted) return;
    final ok = await confirmar(
      context,
      'Importar histórico',
      '${existe ? 'Já existe uma importação anterior: ela será substituída (as vendas feitas no app não são afetadas).\n\n' : ''}'
          'Serão gravadas ${plano.vendas.length} vendas e ${plano.saidas.length} saídas. O estoque atual não é alterado.',
      ok: 'Importar',
    );
    if (!ok || !mounted) return;
    setState(() => _ocupado = true);
    try {
      if (existe) await limparImportacao(loja.db);
      final r = await gravarPlano(loja.db, plano, idUsuario: loja.sessao.idUsuario, agora: loja.agora());
      loja.avisarMudanca();
      if (mounted) {
        setState(() => _resultado = r);
        mostrarMensagem(context, 'Histórico importado.');
      }
    } catch (e) {
      if (mounted) mostrarMensagem(context, 'Falha na importação: $e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _plano;
    final r = _resultado;
    return Rolavel(children: [
      Secao(
        titulo: 'Planilha FLUXO DE CAIXA (.xlsx)',
        ajuda: 'Lê a aba principal e a aba de fornecedores. Abas de backup e cópia são ignoradas. '
            'Os dados ficam só neste aparelho/navegador.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
            'Regras aplicadas automaticamente:\n'
            '1. Variações do mesmo produto viram um único cadastro.\n'
            '2. A quantidade escrita na descrição ("4 PAÇOCAS") é separada do produto.\n'
            '3. Linhas sem TIPO ficam "não informado" para você classificar depois.\n'
            '4. Datas montadas por dia + mês + ano, com correção de erros de digitação.\n'
            '5. Pagamentos combinados ("DINHEIRO E DÉBITO") são separados por forma.\n'
            '6. Balanço com entradas, saídas por destino e compras de fornecedores.',
            style: TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _ocupado ? null : _escolher,
              icon: const Icon(Icons.folder_open),
              label: Text(_arquivo == null ? 'Escolher planilha' : 'Escolher outra'),
            ),
            if (p != null && r == null)
              FilledButton.icon(onPressed: _ocupado ? null : _importar, icon: const Icon(Icons.cloud_upload), label: const Text('Importar agora')),
          ]),
          if (_ocupado) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        ]),
      ),
      if (p != null)
        Secao(
          titulo: 'Prévia: $_arquivo',
          child: Column(children: [
            Grade(larguraMinima: 170, children: [
              Kpi(rotulo: 'Período', valor: p.inicio == null ? '—' : '${Fmt.mesAnoCurto(p.inicio!)} a ${Fmt.mesAnoCurto(p.fim!)}', icone: Icons.date_range),
              Kpi(rotulo: 'Vendas', valor: '${p.vendas.length}', icone: Icons.shopping_bag_outlined, detalhe: Fmt.moeda(p.faturamento)),
              Kpi(rotulo: 'Saídas', valor: '${p.saidas.length}', icone: Icons.call_made, cor: Cores.perigo, detalhe: Fmt.moeda(p.totalSaidas)),
              Kpi(rotulo: 'Produtos (unificados)', valor: '${p.produtos.length}', icone: Icons.sell_outlined, cor: Cores.azul),
              Kpi(rotulo: 'Clientes', valor: '${p.clientes.length}', icone: Icons.people_alt_outlined, cor: Cores.azul),
              Kpi(rotulo: 'Fornecedores', valor: '${p.fornecedores.length}', icone: Icons.local_shipping_outlined, cor: Cores.azul),
            ]),
            const SizedBox(height: 10),
            LinhaValor('Linhas lidas', '${p.linhasLidas}'),
            LinhaValor('Linhas sem valor (ignoradas)', '${p.linhasIgnoradas}'),
            LinhaValor('Quantidades separadas da descrição', '${p.quantidadesSeparadas}'),
            LinhaValor('Vendas sem TIPO (classificar depois)', '${p.semTipo}'),
            LinhaValor('Pagamentos combinados separados', '${p.pagamentosMistos}'),
            LinhaValor('Datas deduzidas pela linha anterior', '${p.datasDeduzidas}'),
            if (p.avisos.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Avisos para conferir (${p.avisos.length})'),
                children: [
                  for (final a in p.avisos.take(200))
                    Align(alignment: Alignment.centerLeft, child: Text('• $a', style: const TextStyle(fontSize: 12.5))),
                  if (p.avisos.length > 200) Text('… e mais ${p.avisos.length - 200}.'),
                ],
              ),
          ]),
        ),
      if (r != null)
        Secao(
          titulo: 'Importação concluída',
          child: Column(children: [
            LinhaValor('Vendas gravadas', '${r.vendas} (${Fmt.moeda(r.faturamento)})'),
            LinhaValor('Saídas gravadas', '${r.saidas} (${Fmt.moeda(r.totalSaidas)})'),
            LinhaValor('Produtos criados', '${r.produtosCriados}'),
            LinhaValor('Clientes criados', '${r.clientesCriados}'),
            LinhaValor('Fornecedores criados', '${r.fornecedoresCriados}'),
            LinhaValor('Contas a receber abertas (fiado / aguardando)', '${r.contasAbertas}'),
            const SizedBox(height: 8),
            const Text(
              'Próximo passo: em Cadastrar produtos › Incompletos, informe custo, tipo e foto de cada produto. '
              'Veja o balanço completo em Análise da loja (período "Todo o histórico").',
              style: TextStyle(color: Cores.textoSec),
            ),
          ]),
        ),
    ]);
  }
}
