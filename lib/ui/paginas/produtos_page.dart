import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../seletores.dart';
import '../tema.dart';
import '../widgets.dart';

/// Cadastrar produtos: lista com filtros, cadastro completo com foto,
/// produtos incompletos (vindos da planilha) e reajuste de preços.
class ProdutosPage extends StatelessWidget {
  const ProdutosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = context.watch<Loja>().sessao.pode('produtos', editar);
    return Abas(
      cabecalho: CabecalhoPagina('Cadastrar produtos',
          subtitulo: 'Ração a granel (kg), fardo, pacote fechado e mercadorias diversas',
          acoes: [
            if (pode)
              FilledButton.icon(
                  icon: const Icon(Icons.add), label: const Text('Novo produto'), onPressed: () => abrirProduto(context, null)),
          ]),
      abas: [
        ('Produtos', Icons.sell_outlined, const ListaProdutos()),
        ('Incompletos', Icons.edit_note, const ListaProdutos(situacaoFixa: 'incompleto')),
        if (pode) ('Reajuste de preços', Icons.percent, const _Reajuste()),
      ],
    );
  }
}

Future<void> abrirProduto(BuildContext context, Produto? p) => abrirFormulario(context,
    titulo: p == null ? 'Novo produto' : 'Editar produto', corpo: (c) => FormProduto(produto: p));

class ListaProdutos extends StatefulWidget {
  final String? situacaoFixa;
  const ListaProdutos({super.key, this.situacaoFixa});

  @override
  State<ListaProdutos> createState() => _ListaProdutosState();
}

class _ListaProdutosState extends State<ListaProdutos> {
  String _texto = '';
  String? _departamento, _especie, _forma;
  String _situacao = 'todos';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('produtos', editar);
    final sit = widget.situacaoFixa ?? _situacao;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Grade(larguraMinima: 190, espaco: 8, children: [
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar nome, marca ou código', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _texto = v),
          ),
          Escolha(rotulo: 'Espécie', valor: _especie, opcoes: especies, permitirVazio: true, textoVazio: 'Todas',
              aoMudar: (v) => setState(() => _especie = v)),
          Escolha(rotulo: 'Forma de venda', valor: _forma, opcoes: formasVenda, permitirVazio: true, textoVazio: 'Todas',
              aoMudar: (v) => setState(() => _forma = v)),
          if (widget.situacaoFixa == null)
            Escolha(
                rotulo: 'Situação',
                valor: _situacao,
                opcoes: const {
                  'todos': 'Todos',
                  'baixo': 'Estoque baixo',
                  'zerado': 'Zerados',
                  'vencendo': 'Perto da validade',
                  'incompleto': 'Cadastro incompleto',
                },
                aoMudar: (v) => setState(() => _situacao = v ?? 'todos')),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: FiltroDepartamentos(valor: _departamento, aoMudar: (v) => setState(() => _departamento = v)),
      ),
      if (widget.situacaoFixa == 'incompleto')
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Produtos criados pela importação da planilha: informe custo, tipo (forma de venda), espécie e foto. '
            'Ao salvar, o produto sai desta lista.',
            style: TextStyle(color: Cores.textoSec, fontSize: 13),
          ),
        ),
      Expanded(
        child: Dados<List<Produto>>(
          chave: (loja.versao, _texto, _departamento, _especie, _forma, sit),
          carregar: () =>
              loja.produtos.listar(texto: _texto, departamento: _departamento, especie: _especie, formaVenda: _forma, situacao: sit),
          construir: (context, lista) {
            if (lista.isEmpty) return const Vazio('Nenhum produto encontrado.', icone: Icons.sell_outlined);
            final hoje = loja.agora();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: lista.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                if (i == 0) return Text('${lista.length} produtos', style: const TextStyle(color: Cores.textoSec));
                final p = lista[i - 1];
                return Card(
                  child: ListTile(
                    leading: Miniatura(p.foto, tamanho: 52),
                    title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text([
                        rotulo(departamentos, p.depto),
                        rotulo(formasVenda, p.formaVenda),
                        if (p.subcategoria != null) p.subcategoria!,
                        if (p.marca != null) p.marca!,
                        if (p.nomeFornecedor != null) 'forn. ${p.nomeFornecedor}',
                      ].join(' · ')),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (p.cadastroIncompleto) const Selo('Incompleto', tipo: 'atencao'),
                        SeloEstoque(produto: p, hoje: hoje),
                      ]),
                    ]),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('${Fmt.moeda(p.precoVenda)}${p.granel ? '/kg' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${Fmt.qtd(p.quantidade)} ${p.granel ? 'kg' : 'un'}', style: const TextStyle(fontSize: 12, color: Cores.textoSec)),
                    ]),
                    onTap: pode ? () => abrirProduto(context, p) : null,
                  ),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

class FormProduto extends StatefulWidget {
  final Produto? produto;
  const FormProduto({super.key, this.produto});

  @override
  State<FormProduto> createState() => _FormProdutoState();
}

class _FormProdutoState extends State<FormProduto> {
  final _form = GlobalKey<FormState>();
  late final p = widget.produto;
  late final _nome = TextEditingController(text: p?.nome);
  late final _marca = TextEditingController(text: p?.marca);
  late final _sub = TextEditingController(text: p?.subcategoria);
  late final _codigo = TextEditingController(text: p?.codigoBarras);
  late final _custo = TextEditingController(text: _m(p?.precoCusto));
  late final _venda = TextEditingController(text: _m(p?.precoVenda));
  late final _inicial = TextEditingController();
  late final _minimo = TextEditingController(text: p == null ? '' : Fmt.qtd(p!.estoqueMinimo));
  late final _maximo = TextEditingController(text: p?.estoqueMaximo == null ? '' : Fmt.qtd(p!.estoqueMaximo!));
  late final _local = TextEditingController(text: p?.localizacao);
  late String _categoria = p?.categoria ?? 'racao';
  late String? _especie = p?.especie;
  late String? _departamento = p?.departamento ?? p?.depto;
  late int? _fornecedor = p?.idFornecedor;
  late String _forma = p?.formaVenda ?? 'und_pct';
  late DateTime? _validade = p?.dataValidade;
  late Uint8List? _foto = p?.foto;

  static String _m(int? c) => (c == null || c == 0) ? '' : (c / 100).toStringAsFixed(2).replaceAll('.', ',');
  String? _vazio(String s) => s.trim().isEmpty ? null : s.trim();

  int get _custoC => Fmt.centavosDeTexto(_custo.text) ?? 0;
  int get _vendaC => Fmt.centavosDeTexto(_venda.text) ?? 0;

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    final loja = context.read<Loja>();
    final novo = Produto(
      id: p?.id,
      nome: _nome.text.trim(),
      categoria: _categoria,
      subcategoria: _vazio(_sub.text),
      especie: _especie,
      marca: _vazio(_marca.text),
      formaVenda: _forma,
      codigoBarras: _vazio(_codigo.text),
      precoCusto: _custoC,
      precoVenda: _vendaC,
      quantidade: p?.quantidade ?? 0,
      estoqueMinimo: Fmt.numeroDeTexto(_minimo.text) ?? 0,
      estoqueMaximo: Fmt.numeroDeTexto(_maximo.text),
      localizacao: _vazio(_local.text),
      dataValidade: _validade,
      foto: _foto,
      cadastroIncompleto: false,
      departamento: _departamento,
      idFornecedor: _fornecedor,
    );
    final ok = await executar(context, () async {
      if (p == null) {
        await loja.produtos.inserir(novo, estoqueInicial: Fmt.numeroDeTexto(_inicial.text) ?? 0);
      } else {
        await loja.produtos.atualizar(novo);
      }
    }, sucesso: 'Produto salvo.');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final margem = _vendaC - _custoC;
    final unidade = _forma == 'granel' ? 'kg' : _forma == 'fardo' ? 'fardos' : 'un';
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        EditorFoto(foto: _foto, icone: Icons.add_a_photo, aoMudar: (f) => setState(() => _foto = f)),
        const SizedBox(height: 14),
        TextFormField(
          controller: _nome,
          decoration: const InputDecoration(labelText: 'Nome do produto', helperText: 'Ex.: Ração Golden Adulto Carne'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome' : null,
        ),
        const SizedBox(height: 12),
        Dados<(List<Fornecedor>, List<String>, List<String>)>(
          chave: context.watch<Loja>().versao,
          carregar: () async {
            final loja = context.read<Loja>();
            return (await loja.fornecedores.listar(), await loja.produtos.marcas(), await loja.produtos.subcategorias());
          },
          construir: (context, d) {
            final (fornecedores, marcas, subs) = d;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Classificação', style: TextStyle(fontWeight: FontWeight.w800)),
              const Text('Departamento › categoria › subcategoria (ex.: Ração cachorro › Ração › Adulto 15 kg)',
                  style: TextStyle(fontSize: 12.5, color: Cores.textoSec)),
              const SizedBox(height: 8),
              Grade(larguraMinima: 220, espaco: 12, children: [
                Escolha(
                    rotulo: 'Departamento',
                    valor: _departamento,
                    opcoes: departamentos,
                    aoMudar: (v) => setState(() => _departamento = v)),
                Escolha(rotulo: 'Categoria', valor: _categoria, opcoes: categorias, aoMudar: (v) => setState(() {
                      _categoria = v ?? _categoria;
                      _departamento = departamentoSugerido(categoria: _categoria, especie: _especie, formaVenda: _forma, subcategoria: _sub.text);
                    })),
                Escolha(
                    rotulo: 'Espécie',
                    valor: _especie,
                    opcoes: especies,
                    permitirVazio: true,
                    textoVazio: 'Não se aplica',
                    aoMudar: (v) => setState(() {
                          _especie = v;
                          _departamento = departamentoSugerido(categoria: _categoria, especie: _especie, formaVenda: _forma, subcategoria: _sub.text);
                        })),
                _Sugestoes(controller: _sub, rotulo: 'Subcategoria', ajuda: 'Ex.: Adulto, Filhote, Lata 350 ml', opcoes: subs),
                Escolha(rotulo: 'Forma de venda (tipo)', valor: _forma, opcoes: formasVenda, aoMudar: (v) => setState(() => _forma = v ?? _forma)),
                TextFormField(
                  controller: _codigo,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Código de barras (opcional)'),
                  validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[0-9]{6,14}$').hasMatch(v!.trim()) ? null : 'Só números (8 a 14)',
                ),
              ]),
              const SizedBox(height: 16),
              const Text('Marca e fornecedor', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Grade(larguraMinima: 220, espaco: 12, children: [
                _Sugestoes(controller: _marca, rotulo: 'Marca', ajuda: 'Ex.: Golden, Special Dog, Reneff', opcoes: marcas),
                Escolha(
                  rotulo: 'Fornecedor desta ração/marca',
                  valor: _fornecedor?.toString(),
                  opcoes: {for (final f in fornecedores) '${f.id}': f.exibicao},
                  permitirVazio: true,
                  textoVazio: fornecedores.isEmpty ? 'Cadastre em Fornecedores' : 'Não informado',
                  aoMudar: (v) => setState(() => _fornecedor = v == null ? null : int.parse(v)),
                ),
              ]),
            ]);
          },
        ),
        const SizedBox(height: 16),
        const Text('Preços', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Grade(larguraMinima: 200, espaco: 12, children: [
          CampoMoeda(_custo, _forma == 'granel' ? 'Custo por kg' : 'Custo unitário', obrigatorio: false, aoMudar: (_) => setState(() {})),
          CampoMoeda(_venda, _forma == 'granel' ? 'Preço de venda por kg' : 'Preço de venda', aoMudar: (_) => setState(() {})),
        ]),
        if (_vendaC > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Margem: ${Fmt.moeda(margem)} (${Fmt.percentual(margem / _vendaC)})${_custoC == 0 ? ' — informe o custo para calcular o lucro' : ''}',
              style: TextStyle(color: margem < 0 ? Cores.perigo : Cores.verde, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 16),
        const Text('Estoque', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Grade(larguraMinima: 180, espaco: 12, children: [
          if (p == null) CampoNumero(_inicial, 'Estoque inicial', sufixo: unidade, obrigatorio: false),
          CampoNumero(_minimo, 'Estoque mínimo', sufixo: unidade, obrigatorio: false),
          CampoNumero(_maximo, 'Estoque máximo (opcional)', sufixo: unidade, obrigatorio: false),
          TextFormField(controller: _local, decoration: const InputDecoration(labelText: 'Localização (opcional)', helperText: 'Ex.: Prateleira 2')),
          CampoData(rotulo: 'Validade (opcional)', valor: _validade, aoMudar: (d) => setState(() => _validade = d)),
        ]),
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Em estoque: ${Fmt.qtd(p!.quantidade)} $unidade. Para mudar a quantidade use Estoque › Ajustes ou Fornecedores › Entrada.',
                style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
          ),
        const SizedBox(height: 20),
        Row(children: [
          if (p != null)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Cores.perigo),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Desativar'),
              onPressed: () async {
                final loja = context.read<Loja>();
                if (!await confirmar(context, 'Desativar produto', 'O produto sai das listas e do caixa. O histórico de vendas é mantido.',
                    ok: 'Desativar', perigo: true)) {
                  return;
                }
                if (!context.mounted) return;
                final ok = await executar(context, () => loja.produtos.desativar(p!.id!), sucesso: 'Produto desativado.');
                if (ok && context.mounted) Navigator.pop(context);
              },
            ),
          const Spacer(),
          FilledButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('Salvar')),
        ]),
      ]),
    );
  }
}

class _Reajuste extends StatefulWidget {
  const _Reajuste();
  @override
  State<_Reajuste> createState() => _ReajusteState();
}

class _ReajusteState extends State<_Reajuste> {
  final _pct = TextEditingController();
  String? _departamento, _categoria, _especie, _marca;
  final List<Produto> _produtos = [];

  Future<List<Produto>> _afetados(Loja loja) async {
    if (_produtos.isNotEmpty) return _produtos;
    return loja.produtos.listar(departamento: _departamento, categoria: _categoria, especie: _especie, marca: _marca, comFoto: false);
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pct = Fmt.numeroDeTexto(_pct.text);
    return Rolavel(children: [
      Secao(
        titulo: 'Reajuste de preços',
        ajuda: 'Aplica um percentual sobre o preço de venda. Use negativo para reduzir (ex.: -5). '
            'Escolha produtos específicos ou filtre por marca, departamento, categoria e espécie.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _pct,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: const InputDecoration(labelText: 'Percentual', suffixText: '%'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(child: Text('Produto / marca específicos', style: TextStyle(fontWeight: FontWeight.w800))),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Escolher produto'),
              onPressed: () async {
                final p = await escolherProduto(context, titulo: 'Produto a reajustar');
                if (p != null && !_produtos.any((x) => x.id == p.id)) setState(() => _produtos.add(p));
              },
            ),
          ]),
          if (_produtos.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in _produtos)
                InputChip(
                  label: Text('${p.nome}${p.marca == null ? '' : ' · ${p.marca}'}'),
                  onDeleted: () => setState(() => _produtos.remove(p)),
                ),
            ]),
          if (_produtos.isEmpty) ...[
            const SizedBox(height: 8),
            Dados<List<String>>(
              chave: loja.versao,
              carregar: loja.produtos.marcas,
              construir: (context, marcas) => Grade(larguraMinima: 200, espaco: 12, children: [
                Escolha(rotulo: 'Marca', valor: _marca, opcoes: {for (final m in marcas) m: m}, permitirVazio: true, textoVazio: 'Todas',
                    aoMudar: (v) => setState(() => _marca = v)),
                Escolha(rotulo: 'Departamento', valor: _departamento, opcoes: departamentos, permitirVazio: true, textoVazio: 'Todos',
                    aoMudar: (v) => setState(() => _departamento = v)),
                Escolha(rotulo: 'Categoria', valor: _categoria, opcoes: categorias, permitirVazio: true, textoVazio: 'Todas',
                    aoMudar: (v) => setState(() => _categoria = v)),
                Escolha(rotulo: 'Espécie', valor: _especie, opcoes: especies, permitirVazio: true, textoVazio: 'Todas',
                    aoMudar: (v) => setState(() => _especie = v)),
              ]),
            ),
          ],
        ]),
      ),
      Dados<List<Produto>>(
        chave: (loja.versao, _departamento, _categoria, _especie, _marca, _produtos.length),
        carregar: () => _afetados(loja),
        construir: (context, l) => Secao(
          titulo: 'Prévia: ${l.length} produtos',
          child: Column(children: [
            if (l.isEmpty) const Vazio('Nenhum produto com esses filtros.'),
            for (final p in l.take(60))
              LinhaValor(
                '${p.nome}${p.marca == null ? '' : ' · ${p.marca}'}',
                pct == null
                    ? Fmt.moeda(p.precoVenda)
                    : '${Fmt.moeda(p.precoVenda)}  →  ${Fmt.moeda((p.precoVenda * (1 + pct / 100)).round().clamp(0, 1 << 40))}',
              ),
            if (l.length > 60) Text('… e mais ${l.length - 60}.'),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                icon: const Icon(Icons.price_change),
                label: const Text('Aplicar reajuste'),
                onPressed: l.isEmpty
                    ? null
                    : () async {
                        if (pct == null || pct == 0) {
                          mostrarMensagem(context, 'Informe o percentual.', erro: true);
                          return;
                        }
                        if (!await confirmar(context, 'Aplicar reajuste', 'Reajustar em ${Fmt.qtd(pct)}% o preço de ${l.length} produtos?')) return;
                        if (!context.mounted) return;
                        var n = 0;
                        final ok = await executar(context, () async {
                          n = await loja.produtos.reajustar(percentual: pct, idProdutos: [for (final p in l) p.id!]);
                        });
                        if (ok && context.mounted) {
                          mostrarMensagem(context, '$n produtos reajustados.');
                          setState(_produtos.clear);
                        }
                      },
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Campo de texto com sugestões do que já foi cadastrado.
class _Sugestoes extends StatefulWidget {
  final TextEditingController controller;
  final String rotulo;
  final String ajuda;
  final List<String> opcoes;
  const _Sugestoes({required this.controller, required this.rotulo, required this.ajuda, required this.opcoes});

  @override
  State<_Sugestoes> createState() => _SugestoesState();
}

class _SugestoesState extends State<_Sugestoes> {
  final _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rotulo = widget.rotulo, ajuda = widget.ajuda, opcoes = widget.opcoes;
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _foco,
      optionsBuilder: (v) {
        final t = v.text.trim().toLowerCase();
        return opcoes.where((o) => t.isEmpty || o.toLowerCase().contains(t)).take(12);
      },
      fieldViewBuilder: (context, c, foco, enviar) => TextFormField(
        controller: c,
        focusNode: foco,
        decoration: InputDecoration(labelText: '$rotulo (opcional)', helperText: ajuda),
      ),
      optionsViewBuilder: (context, escolher, lista) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
            child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [
              for (final o in lista) ListTile(dense: true, title: Text(o), onTap: () => escolher(o)),
            ]),
          ),
        ),
      ),
    );
  }
}
