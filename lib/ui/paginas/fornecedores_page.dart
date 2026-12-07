import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../seletores.dart';
import '../tema.dart';
import '../widgets.dart';

/// Fornecedores: cadastro, entrada de mercadoria (atualiza estoque e custo
/// médio, gera conta a pagar ou saída de caixa) e histórico de compras.
class FornecedoresPage extends StatelessWidget {
  const FornecedoresPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = context.watch<Loja>().sessao.pode('fornecedores', editar);
    return Abas(
      cabecalho: CabecalhoPagina('Fornecedores', subtitulo: 'Cadastro, entrada de mercadoria e histórico de compras', acoes: [
        if (pode)
          FilledButton.icon(
              icon: const Icon(Icons.add_business), label: const Text('Novo fornecedor'), onPressed: () => _abrirForm(context, null)),
      ]),
      abas: [
        ('Fornecedores', Icons.local_shipping_outlined, const _Lista()),
        if (pode) ('Entrada de mercadoria', Icons.move_to_inbox, const _Entrada()),
        ('Histórico de entradas', Icons.history, const _Historico()),
      ],
    );
  }
}

Future<void> _abrirForm(BuildContext context, Fornecedor? f) =>
    abrirFormulario(context, titulo: f == null ? 'Novo fornecedor' : 'Editar fornecedor', corpo: (c) => _Form(f: f));

class _Lista extends StatefulWidget {
  const _Lista();
  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> {
  String _t = '';
  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: TextField(
          decoration: const InputDecoration(labelText: 'Buscar fornecedor', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => _t = v),
        ),
      ),
      Expanded(
        child: Dados<List<Fornecedor>>(
          chave: (loja.versao, _t),
          carregar: () => loja.fornecedores.listar(filtro: _t),
          construir: (context, l) => l.isEmpty
              ? const Vazio('Nenhum fornecedor cadastrado.', icone: Icons.local_shipping_outlined)
              : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                  for (final f in l)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: Cores.okFundo, child: Icon(Icons.local_shipping, color: Cores.verde)),
                        title: Text(f.exibicao, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          if (f.contato != null) f.contato!,
                          if (f.telefone != null) f.telefone!,
                          if (f.cidade != null) f.cidade!,
                          if (f.condicaoPagamento != null) f.condicaoPagamento!,
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => abrirFormulario(context, titulo: f.exibicao, corpo: (c) => _Detalhe(f: f)),
                      ),
                    ),
                ]),
        ),
      ),
    ]);
  }
}

class _Detalhe extends StatelessWidget {
  final Fornecedor f;
  const _Detalhe({required this.f});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('fornecedores', editar);
    return Dados<(Map<String, Object?>, List<Map<String, Object?>>, List<Produto>)>(
      chave: loja.versao,
      carregar: () async => (
        await loja.fornecedores.resumo(f.id!),
        await loja.fornecedores.entradas(idFornecedor: f.id),
        await loja.produtos.listar(idFornecedor: f.id, comFoto: false),
      ),
      construir: (context, d) {
        final (r, entradas, produtos) = d;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Grade(larguraMinima: 160, children: [
            Kpi(rotulo: 'Total pago', valor: Fmt.moeda(r['total'] as num? ?? 0), icone: Icons.payments_outlined),
            Kpi(rotulo: 'Em aberto', valor: Fmt.moeda(r['aberto'] as num? ?? 0), icone: Icons.schedule, cor: Cores.serie[3]),
            Kpi(rotulo: 'Entradas', valor: '${r['entradas'] ?? 0}', icone: Icons.move_to_inbox, cor: Cores.azul),
          ]),
          const SizedBox(height: 12),
          if (f.documento != null) LinhaValor('CNPJ/CPF', f.documento!),
          if (f.email != null) LinhaValor('E-mail', f.email!),
          if (f.pix != null) LinhaValor('Chave Pix', f.pix!),
          if (f.prazoEntregaDias != null) LinhaValor('Prazo de entrega', '${f.prazoEntregaDias} dias'),
          if (f.observacao != null) LinhaValor('Observação', f.observacao!),
          if (f.condicaoPagamento != null) LinhaValor('Pagamento', f.condicaoPagamento!),
          const SizedBox(height: 12),
          Text('Rações / produtos deste fornecedor (${produtos.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
          if (produtos.isEmpty)
            const Text('Nenhum produto vinculado. Escolha o fornecedor no cadastro do produto.', style: TextStyle(color: Cores.textoSec)),
          for (final p in produtos)
            LinhaValor('${p.nome}${p.marca == null ? '' : ' · ${p.marca}'}', '${Fmt.qtd(p.quantidade)} em estoque'),
          const SizedBox(height: 12),
          const Text('Últimas entradas', style: TextStyle(fontWeight: FontWeight.w800)),
          if (entradas.isEmpty) const Vazio('Nenhuma entrada registrada.'),
          for (final e in entradas)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${Fmt.data(DateTime.parse(e['data_hora'] as String))} · ${e['itens']} itens'),
              subtitle: e['documento'] == null ? null : Text('Doc. ${e['documento']}'),
              trailing: Text(Fmt.moeda(e['valor_total'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 16),
          if (pode)
            Row(children: [
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Cores.perigo),
                icon: const Icon(Icons.archive_outlined),
                label: const Text('Desativar'),
                onPressed: () async {
                  if (!await confirmar(context, 'Desativar fornecedor', 'O histórico é mantido.', ok: 'Desativar', perigo: true)) return;
                  if (!context.mounted) return;
                  final ok = await executar(context, () => loja.fornecedores.desativar(f.id!), sucesso: 'Fornecedor desativado.');
                  if (ok && context.mounted) Navigator.pop(context);
                },
              ),
              const Spacer(),
              FilledButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Editar'),
                onPressed: () {
                  Navigator.pop(context);
                  _abrirForm(context, f);
                },
              ),
            ]),
        ]);
      },
    );
  }
}

class _Form extends StatefulWidget {
  final Fornecedor? f;
  const _Form({this.f});
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _form = GlobalKey<FormState>();
  late final f = widget.f;
  late final _nome = TextEditingController(text: f?.nome);
  late final _apelido = TextEditingController(text: f?.apelido);
  late final Set<String> _condicoes = {
    for (final c in (f?.condicaoPagamento ?? '').split(RegExp(r'\s*[,;]\s*'))) if (condicoesFornecedor.contains(c.trim())) c.trim(),
  };
  late final _condExtra = TextEditingController(
      text: (f?.condicaoPagamento ?? '')
          .split(RegExp(r'\s*[,;]\s*'))
          .where((c) => c.trim().isNotEmpty && !condicoesFornecedor.contains(c.trim()))
          .join(', '));
  late final _doc = TextEditingController(text: f?.documento);
  late final _contato = TextEditingController(text: f?.contato);
  late final _tel = TextEditingController(text: f?.telefone);
  late final _email = TextEditingController(text: f?.email);
  late final _cidade = TextEditingController(text: f?.cidade);
  late final _prazo = TextEditingController(text: f?.prazoEntregaDias?.toString());
  late final _pix = TextEditingController(text: f?.pix);
  late final _obs = TextEditingController(text: f?.observacao);

  String? _v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextFormField(
          controller: _apelido,
          decoration: const InputDecoration(
              labelText: 'Nome do fornecedor (como a loja chama)', helperText: 'Ex.: Fabinho Morcego', prefixIcon: Icon(Icons.badge_outlined)),
        ),
        const SizedBox(height: 12),
        TextFormField(controller: _nome, decoration: const InputDecoration(labelText: 'Razão social / empresa'), validator: (v) => Validadores.texto(v, campo: 'a razão social')),
        const SizedBox(height: 12),
        Grade(larguraMinima: 220, espaco: 12, children: [
          TextFormField(controller: _doc, decoration: const InputDecoration(labelText: 'CNPJ/CPF (opcional)')),
          TextFormField(controller: _contato, decoration: const InputDecoration(labelText: 'Contato / vendedor')),
          TextFormField(controller: _tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone / WhatsApp')),
          TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail')),
          TextFormField(controller: _cidade, decoration: const InputDecoration(labelText: 'Cidade')),
          TextFormField(controller: _prazo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Prazo de entrega', suffixText: 'dias')),
          TextFormField(controller: _pix, decoration: const InputDecoration(labelText: 'Chave Pix')),
        ]),
        const SizedBox(height: 14),
        const Text('Formas de pagamento aceitas pelo fornecedor', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in condicoesFornecedor)
            FilterChip(
              label: Text(c),
              selected: _condicoes.contains(c),
              onSelected: (v) => setState(() => v ? _condicoes.add(c) : _condicoes.remove(c)),
            ),
        ]),
        const SizedBox(height: 8),
        TextFormField(controller: _condExtra, decoration: const InputDecoration(labelText: 'Prazo / detalhe (opcional)', helperText: 'Ex.: boleto 28 dias, 3x sem juros')),
        const SizedBox(height: 12),
        TextFormField(controller: _obs, maxLength: 120, decoration: const InputDecoration(labelText: 'Observação')),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Salvar'),
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final loja = context.read<Loja>();
            final ok = await executar(
              context,
              () => loja.fornecedores.salvar(Fornecedor(
                id: f?.id,
                nome: _nome.text.trim(),
                documento: _v(_doc),
                contato: _v(_contato),
                telefone: _v(_tel),
                email: _v(_email),
                cidade: _v(_cidade),
                prazoEntregaDias: int.tryParse(_prazo.text.trim()),
                condicaoPagamento: [
                  ...condicoesFornecedor.where(_condicoes.contains),
                  if (_condExtra.text.trim().isNotEmpty) _condExtra.text.trim(),
                ].join(', '),
                apelido: _v(_apelido),
                pix: _v(_pix),
                observacao: _v(_obs),
              )),
              sucesso: 'Fornecedor salvo.',
            );
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

class _ItemEntrada {
  final Produto produto;
  final TextEditingController qtd = TextEditingController();
  final TextEditingController custo;
  DateTime? validade;
  _ItemEntrada(this.produto)
      : custo = TextEditingController(text: produto.precoCusto == 0 ? '' : (produto.precoCusto / 100).toStringAsFixed(2).replaceAll('.', ','));
  double get q => Fmt.numeroDeTexto(qtd.text) ?? 0;
  int get c => Fmt.centavosDeTexto(custo.text) ?? 0;
}

class _Entrada extends StatefulWidget {
  const _Entrada();
  @override
  State<_Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<_Entrada> {
  Fornecedor? _fornecedor;
  final List<_ItemEntrada> _itens = [];
  final _frete = TextEditingController();
  final _doc = TextEditingController();
  bool _pagoAgora = false;
  String _forma = 'boleto';
  int _parcelas = 1;
  int _intervalo = 30;
  DateTime? _vencimento;

  int get _total => _itens.fold<int>(0, (s, i) => s + (i.q * i.c).round()) + (Fmt.centavosDeTexto(_frete.text) ?? 0);

  Future<void> _registrar() async {
    final loja = context.read<Loja>();
    final ok = await executar(context, () async {
      await loja.fornecedores.registrarEntrada(
        idFornecedor: _fornecedor?.id,
        itens: [for (final i in _itens) (idProduto: i.produto.id!, quantidade: i.q, custoUnitario: i.c, validade: i.validade)],
        frete: Fmt.centavosDeTexto(_frete.text) ?? 0,
        documento: _doc.text.trim().isEmpty ? null : _doc.text.trim(),
        pagoAgora: _pagoAgora,
        formaPagamento: _forma,
        parcelas: _parcelas,
        intervaloDias: _intervalo,
        primeiroVencimento: _vencimento,
      );
    }, sucesso: 'Entrada registrada: estoque e custo atualizados.');
    if (ok) {
      setState(() {
        _itens.clear();
        _frete.clear();
        _doc.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Rolavel(children: [
      Secao(
        titulo: '1. Fornecedor e nota',
        child: Grade(larguraMinima: 240, espaco: 12, children: [
          Dados<List<Fornecedor>>(
            chave: loja.versao,
            carregar: () => loja.fornecedores.listar(),
            construir: (context, l) => Escolha(
              rotulo: 'Fornecedor',
              valor: _fornecedor?.id?.toString(),
              opcoes: {for (final f in l) '${f.id}': f.exibicao},
              permitirVazio: true,
              textoVazio: 'Sem fornecedor',
              aoMudar: (v) => setState(() => _fornecedor = v == null ? null : l.firstWhere((f) => '${f.id}' == v)),
            ),
          ),
          TextField(controller: _doc, decoration: const InputDecoration(labelText: 'Nº da nota / documento (opcional)')),
          CampoMoeda(_frete, 'Frete (rateado no custo)', obrigatorio: false, aoMudar: (_) => setState(() {})),
        ]),
      ),
      Secao(
        titulo: '2. Produtos recebidos',
        acao: TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Adicionar produto'),
          onPressed: () async {
            final p = await escolherProduto(context);
            if (p != null) setState(() => _itens.add(_ItemEntrada(p)));
          },
        ),
        child: Column(children: [
          if (_itens.isEmpty) const Vazio('Adicione os produtos da nota.', icone: Icons.add_shopping_cart),
          for (final i in _itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${i.produto.nome} (${rotulo(formasVenda, i.produto.formaVenda)})', style: const TextStyle(fontWeight: FontWeight.w700))),
                  IconButton(tooltip: 'Remover', icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _itens.remove(i))),
                ]),
                Grade(larguraMinima: 160, espaco: 8, children: [
                  TextField(
                    controller: i.qtd,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Quantidade', suffixText: i.produto.granel ? 'kg' : 'un'),
                    onChanged: (_) => setState(() {}),
                  ),
                  CampoMoeda(i.custo, i.produto.granel ? 'Custo por kg' : 'Custo unitário', aoMudar: (_) => setState(() {})),
                  CampoData(rotulo: 'Validade do lote', valor: i.validade, aoMudar: (d) => setState(() => i.validade = d)),
                ]),
              ]),
            ),
        ]),
      ),
      Secao(
        titulo: '3. Pagamento',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('A prazo (contas a pagar)'), icon: Icon(Icons.event)),
              ButtonSegment(value: true, label: Text('Pago agora (saída do caixa)'), icon: Icon(Icons.payments)),
            ],
            selected: {_pagoAgora},
            onSelectionChanged: (s) => setState(() => _pagoAgora = s.first),
          ),
          const SizedBox(height: 12),
          Grade(larguraMinima: 200, espaco: 12, children: [
            Escolha(rotulo: 'Forma de pagamento', valor: _forma, opcoes: formasPagamentoSaida, aoMudar: (v) => setState(() => _forma = v ?? _forma)),
            if (!_pagoAgora) ...[
              Escolha(
                  rotulo: 'Parcelas',
                  valor: '$_parcelas',
                  opcoes: {for (var n = 1; n <= 12; n++) '$n': n == 1 ? 'À vista (1x)' : '${n}x'},
                  aoMudar: (v) => setState(() => _parcelas = int.parse(v ?? '1'))),
              Escolha(
                  rotulo: 'Intervalo',
                  valor: '$_intervalo',
                  opcoes: const {'7': '7 dias', '14': '14 dias', '15': '15 dias', '21': '21 dias', '28': '28 dias', '30': '30 dias'},
                  aoMudar: (v) => setState(() => _intervalo = int.parse(v ?? '30'))),
              CampoData(rotulo: '1º vencimento', valor: _vencimento, aoMudar: (d) => setState(() => _vencimento = d)),
            ],
          ]),
          const SizedBox(height: 14),
          LinhaValor('Total da entrada', Fmt.moeda(_total), destaque: true),
          if (!_pagoAgora && _parcelas > 1) LinhaValor('Parcelas', '$_parcelas × ${Fmt.moeda(_total ~/ _parcelas)}'),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _itens.isEmpty ? null : _registrar,
              icon: const Icon(Icons.check),
              label: const Text('Registrar entrada'),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Historico extends StatelessWidget {
  const _Historico();
  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<List<Map<String, Object?>>>(
      chave: loja.versao,
      carregar: () => loja.fornecedores.entradas(limite: 300),
      construir: (context, l) => l.isEmpty
          ? const Vazio('Nenhuma entrada de mercadoria registrada.', icone: Icons.history)
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
              for (final e in l)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.move_to_inbox, color: Cores.verde),
                    title: Text('${e['fornecedor'] ?? 'Sem fornecedor'} · ${e['itens']} itens'),
                    subtitle: Text([
                      Fmt.dataHora(DateTime.parse(e['data_hora'] as String)),
                      if (e['documento'] != null) 'Doc. ${e['documento']}',
                      if ((e['frete'] as num? ?? 0) > 0) 'frete ${Fmt.moeda(e['frete'] as num)}',
                    ].join(' · ')),
                    trailing: Text(Fmt.moeda(e['valor_total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
    );
  }
}
