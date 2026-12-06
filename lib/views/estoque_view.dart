import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/produto.dart';
import '../utils/formatters.dart';
import '../viewmodels/estoque_viewmodel.dart';
import 'tema.dart';
import 'widgets.dart';

/// Lista de produtos e cadastro/edição (RF02).
class EstoqueView extends StatefulWidget {
  const EstoqueView({super.key});

  @override
  State<EstoqueView> createState() => _EstoqueViewState();
}

class _EstoqueViewState extends State<EstoqueView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<EstoqueViewModel>().carregar());
  }

  void _abrirFormulario([Produto? p]) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => FormProdutoView(produto: p)));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EstoqueViewModel>();
    final hoje = DateTime.now();
    return Scaffold(
      appBar: Cabecalho(
        titulo: 'Estoque',
        subtitulo: '${vm.produtos.length} produtos ativos',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Buscar produto',
              prefixIcon: Icon(Icons.search),
              counterText: '',
            ),
            onChanged: (t) => vm.carregar(filtro: t),
          ),
          const SizedBox(height: 10),
          if (vm.produtos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nenhum produto cadastrado. Toque em "Cadastrar produto".',
                  style: TextStyle(color: Cores.textoSec)),
            ),
          for (final p in vm.produtos)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Cores.borda),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                minVerticalPadding: 10,
                title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${Fmt.moeda(p.precoVenda)} · Atual: ${p.quantidade} ${p.unidade}. · Mínimo: ${p.estoqueMinimo}'
                  '${p.dataValidade != null ? '\nValidade: ${Fmt.data(p.dataValidade!)}' : ''}',
                ),
                trailing: p.estoqueBaixo
                    ? const SeloStatus(TipoAlerta.estoque)
                    : (p.vencendo(hoje)
                        ? SeloStatus((p.diasParaVencer(hoje) ?? 0) < 0
                            ? TipoAlerta.vencido
                            : TipoAlerta.validade)
                        : null),
                onTap: () => _abrirFormulario(p),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton.icon(
            key: const Key('botaoCadastrarProduto'),
            onPressed: () => _abrirFormulario(),
            icon: const Icon(Icons.add),
            label: const Text('Cadastrar produto'),
          ),
        ),
      ),
    );
  }
}

class FormProdutoView extends StatefulWidget {
  final Produto? produto;
  const FormProdutoView({super.key, this.produto});

  @override
  State<FormProdutoView> createState() => _FormProdutoViewState();
}

class _FormProdutoViewState extends State<FormProdutoView> {
  late final TextEditingController _nome, _custo, _venda, _qtd, _min;
  late String _categoria, _unidade;
  DateTime? _validade;
  Map<String, String> _erros = {};

  @override
  void initState() {
    super.initState();
    final p = widget.produto;
    String centavos(int? c) =>
        c == null ? '' : (c / 100).toStringAsFixed(2).replaceAll('.', ',');
    _nome = TextEditingController(text: p?.nome ?? '');
    _custo = TextEditingController(text: centavos(p?.precoCusto));
    _venda = TextEditingController(text: centavos(p?.precoVenda));
    _qtd = TextEditingController(text: p?.quantidade.toString() ?? '');
    _min = TextEditingController(text: p?.estoqueMinimo.toString() ?? '');
    _categoria = p?.categoria ?? 'racao';
    _unidade = p?.unidade ?? 'un';
    _validade = p?.dataValidade;
  }

  @override
  void dispose() {
    for (final c in [_nome, _custo, _venda, _qtd, _min]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    final vm = context.read<EstoqueViewModel>();
    final nav = Navigator.of(context);
    final produto = Produto(
      id: widget.produto?.id,
      nome: _nome.text,
      categoria: _categoria,
      unidade: _unidade,
      precoCusto: Fmt.centavosDeTexto(_custo.text) ?? 0,
      precoVenda: Fmt.centavosDeTexto(_venda.text) ?? 0,
      quantidade: int.tryParse(_qtd.text.trim()) ?? -1,
      estoqueMinimo: int.tryParse(_min.text.trim()) ?? -1,
      dataValidade: _validade,
    );
    final erros = await vm.salvar(produto);
    if (!mounted) return;
    setState(() => _erros = erros);
    if (erros.isEmpty) nav.pop();
  }

  InputDecoration _dec(String rotulo, String campo, {String? dica}) =>
      InputDecoration(labelText: rotulo, helperText: dica, errorText: _erros[campo]);

  @override
  Widget build(BuildContext context) {
    final editando = widget.produto != null;
    return Scaffold(
      appBar: Cabecalho(
        titulo: editando ? 'Editar produto' : 'Novo produto',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              key: const Key('campoNome'),
              controller: _nome,
              maxLength: 80,
              decoration: _dec('Nome do produto', 'nome')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _categoria,
            decoration: _dec('Categoria', 'categoria'),
            items: [
              for (final c in categoriasProduto)
                DropdownMenuItem(value: c, child: Text(nomesCategoria[c]!)),
            ],
            onChanged: (v) => setState(() => _categoria = v!),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: _unidade,
            decoration: _dec('Unidade', 'unidade'),
            items: [
              for (final u in unidadesProduto) DropdownMenuItem(value: u, child: Text(u)),
            ],
            onChanged: (v) => setState(() => _unidade = v!),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                  controller: _custo,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dec('Preço de custo (R\$)', 'precoCusto')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                  controller: _venda,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dec('Preço de venda (R\$)', 'precoVenda')),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                  controller: _qtd,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Quantidade', 'quantidade')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                  controller: _min,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Estoque mínimo', 'estoqueMinimo')),
            ),
          ]),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () async {
              final hoje = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _validade ?? hoje,
                firstDate: DateTime(hoje.year - 1),
                lastDate: DateTime(hoje.year + 10),
                helpText: 'Data de validade',
              );
              if (d != null) setState(() => _validade = d);
            },
            icon: const Icon(Icons.event),
            label: Text(_validade == null
                ? 'Data de validade (opcional)'
                : 'Validade: ${Fmt.data(_validade!)}'),
          ),
          if (_validade != null)
            TextButton(
                onPressed: () => setState(() => _validade = null),
                child: const Text('Remover validade')),
          if (_erros.isNotEmpty) ...[
            const SizedBox(height: 10),
            const MensagemErro('Corrija os campos destacados para salvar.'),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('botaoSalvarProduto'),
            onPressed: _salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar'),
          ),
          if (editando) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final vm = context.read<EstoqueViewModel>();
                final nav = Navigator.of(context);
                await vm.desativar(widget.produto!.id!);
                nav.pop();
              },
              icon: const Icon(Icons.visibility_off_outlined),
              label: const Text('Desativar produto'),
            ),
          ],
        ],
      ),
    );
  }
}
